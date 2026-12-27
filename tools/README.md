# Library reference checks

Use Python 3.10+ on a checkout of `lml-std` or `lml-ext`. No dependencies outside
the standard library, network calls or execution of the inspected project.
Python isn't part of the compiler, bootstrap or published packages.

```sh
python3 tools/test_api.py
python3 tools/api.py ../lml-std --write   # regenerate marked docs/api pages
python3 tools/api.py ../lml-std           # check, including stale and orphan pages
python3 tools/api.py ../lml-ext --report  # include potential duplicate/wrapper hints
python3 tools/api.py ../lml-ext --diff ../other-checkout
```

Document each public definition (including platform variants) with a single
`; API: ` line immediately before `define`. Explain behavior a type cannot
express: units, preconditions, invalid inputs, result interpretation, lifetime,
synchronization or numerical limits as relevant. Do not just restate the name.
Keep text identical for one API across targets and describe exceptions explicitly.
A direct call in `tests/*.ll` must check observable behavior. Link checks are
source-based: even a direct call may not run on every platform. CI also builds
and runs the native suites. No percentage here measures executed instructions.

This scanner targets the repositories' unquoted `@lml_*` headers, one-line
return types, argument lists with simple attributes and top-level closing braces.
Sources come from the single-level module manifests. It checks selected target
overlap, local `declare`/`define` types (not external dependencies), named Lml
structure spellings, direct test calls, ambiguous suffixes and simple visible
violations of memory/capture attributes. The wrapper report is advisory; sharing
instructions is not a reason to remove independent contracts. The checker
cannot prove memory effects, actual machine layouts or semantic correctness.
Use LLVM verification, `lml lint` and target builds in addition to this check.
`--diff` compares the exported type/target and named layout snapshots of two
source trees following these conventions. Exit: 0 OK, 1 delta, 2 invalid input.

## Optional Linux microbenchmarks

`microbench.c` is a common host-only runner for the two libraries. Each library's
`tools/build-bench.sh` compiles its own kernels and this runner with Clang 23.
Use `build/microbench --check` for known-answer and repeatability checks without
measuring performance. For measurements pass **individual decimal CPU IDs** from
an independently verified physical performance-core set. The runner refuses
empty, duplicate or disallowed IDs; it cannot infer the processor's core types.

Workers are pinned one per ID. Each kernel gets one warm-up and seven recorded
rounds, with the starting kernel rotated. Identical inputs must yield identical
finite checksums for every worker and round. CSV `Mcall_s` is aggregate throughput
across all workers, from the first start to the last stop, not inverse per-call
latency. No I/O, pinning or worker creation is timed. Kernel loop/input generation,
ordinary ABI calls and checksum accumulation are timed; no cross-module LTO or
fast math. Use identical conditions, report the median and spread, and keep the
machine free of competing work. CI never runs timing trials.

### Implicit LLVM memory libcalls

After bootstrap, run `python3 tools/test_libcalls.py` with LLVM 23 on `PATH`.
The native test builds and runs a temporary CLI project with both full and
local thin LTO. It uses a volatile length, copies nonuniform bytes, moves an
overlapping range and only then fills the source: a fill *before* copying
can fold the copy into another fill. It checks output bytes and the platform
import policy (static Linux, kernel32 on Windows, libSystem on macOS).
On macOS it also rejects unresolved memory primitives: the standalone runtime,
not libSystem, must supply those. This exercises the CLI's Mach-O path, not
an assumption that ELF's LTO behavior applies there.

On Linux, the archive test uses `llvm-extract` on the bootstrap standard
library and `llvm-ar` to build a bitcode archive. The same caller must fail
without all three symbols, then link without an explicit reference to any
of them. Maps are checked for x64 and arm64 ELF and COFF, full and local thin
LTO. This part is a link test, not execution on foreign hosts. No distributed
ThinLTO or Mach-O archive support is assumed.

## Optional Linux x86-64 perf build

For a trusted local Zero-CRT project, run these from the project directory
(important for relative `.incbin` paths). Use the same LLVM 23 toolchain,
including `llvm-config`, its development headers and libraries, `clang++`,
`ld.lld` and `llvm-readelf`, and Python 3.10+. This is a host utility, not a
compiler dependency, new CLI flag, sample profile or PGO training step.

```sh
lml build --opt O3 --lto full --rebuild -o build/control/app
python3 /path/to/lml/tools/unwind.py build/control/app
# new executable: build/control/unwind/app
```

Use the fresh executable in place; do not copy it, edit the cache or run a
concurrent build. The tool consumes its trusted local v2 link stamp (not an
integrity check), with no external libraries, no CPU override or `native` /
`x86-64-v3`. It rewrites private copies of the ordered application and
library bitcode with asynchronous `uwtable`, keeping the originals and
stamps intact. LLD retains symbols and separates code pages to avoid
ambiguous mappings for perf/libdw. No frame pointers or debug lines are
forced. Inline assembly, naked functions, startup and thread stack switches
may terminate a chain; inlined calls do not have separate physical frames.
Do not use the relink for timing. Run `python3 tools/test_unwind.py` from
the compiler checkout after bootstrap to test the diagnostic path.

### Packed math code generation

Run `python3 tools/test_packed_math.py` with LLVM 23, LLD and a sibling
`lml-std` checkout containing packed binary64 math (or set `LML_STD_DIR`).
This optional integration test links each FP32/FP64 exp4 and log4 entry as
an isolated static x86-64-v3 ELF with Full LTO. It checks for packed arithmetic,
scalar calls and dynamic dependencies, without running target code or measuring
performance. The independent MPFR oracle lives in `lml-std/tools/check-math.sh`.
