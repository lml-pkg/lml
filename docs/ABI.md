# lml Manifest, Target & Zero-CRT Conventions

This document defines the target contract, manifest schemas, security invariants, and LLVM IR linting rules enforced by [`lml-pkg/lml`](https://github.com/lml-pkg/lml). Standard library package layouts live in [`lml-pkg/lml-std`](https://github.com/lml-pkg/lml-std).

## Targets & Linking Contract

Portable `.ll` modules omit hardcoded `target datalayout` and `target triple` headers; `lml` passes `-target <triple> -Wno-override-module` to `clang` for the active build target:

| Target | Triple | Linker | Runtime Contract | Verification (Fail-Closed) |
|---|---|---|---|---|
| `windows-x64` | `x86_64-pc-windows-msvc` | `lld-link /MACHINE:X64 /NODEFAULTLIB` | Win32 system DLLs only (`KERNEL32.dll` minimum) | `llvm-readobj --coff-imports` requires a COFF header, complete named import blocks, and `kernel32.dll` |
| `windows-arm64` | `aarch64-pc-windows-msvc` | `lld-link /MACHINE:ARM64 /NODEFAULTLIB` | Win32 system DLLs only (`KERNEL32.dll` minimum; custom ARM64 `__chkstk`) | `llvm-readobj --coff-imports` requires a COFF header, complete named import blocks, and `kernel32.dll` |
| `linux-x64` | `x86_64-unknown-linux-gnu` | `ld.lld -static` (fallback `clang -nostdlib -static`) | Direct Linux kernel `syscall` (zero libc, zero dynamic loader) | `llvm-readobj --file-headers --program-headers --needed-libs` requires an executable ELF, no `PT_INTERP`, and one closed, empty `NeededLibraries []` section |
| `linux-arm64` | `aarch64-unknown-linux-gnu` | `ld.lld -static` (fallback `clang -nostdlib -static`) | Direct Linux kernel `svc #0` (zero libc, zero dynamic loader) | `llvm-readobj --file-headers --program-headers --needed-libs` requires an executable ELF, no `PT_INTERP`, and one closed, empty `NeededLibraries []` section |
| `macos-arm64` | `arm64-apple-macos11` | `clang -nostdlib -Wl,-dead_strip -lSystem` | `/usr/lib/libSystem.B.dylib` only (macOS blocks raw user syscalls) | `otool -L` (fallback `llvm-objdump --macho --dylibs-used`) allows `/usr/lib/libSystem.B.dylib` only (plus `/System/Library/Frameworks/*` and `/usr/lib/libobjc.*` when explicit `libs` are declared) and rejects `libc++`, `libstdc++`, `libgcc`, `/opt/homebrew`, `/usr/local`, `libswift` |

### Fail-Closed Verification & `allowCrt` Propagation

Both `lml build` and `lml test` verify staged binaries before installation or execution. A missing checker, nonzero exit, or malformed report fails the command. Each test invocation links a private runner and removes it after use. Only `build` accepts `--no-check`. Both commands skip verification when `allowCrt` applies or Linux links dynamically.

- **Linux** links with `--fatal-warnings` so a missing entry symbol fails the link. Optimized LLD links use `--icf=safe` to preserve the identity of address-taken functions. Numeric entry addresses are rejected. The CLI checks that the ELF entry lies in the file-backed part of an executable `PT_LOAD` segment. An interpreter or even one needed library disqualifies a static binary.
- **Windows** adds `kernel32.lib` if the merged libraries omit it, comparing names case-insensitively. The PE checker rejects incomplete imports, unknown DLLs, and CRT families including `ucrt*`, `vcruntime*`, `msvcr*`, `msvcp*`, `concrt*`, and `api-ms-win-crt*`. The bootstrap executable may import only Kernel32.
- **macOS** requires a nonempty Mach-O dependency list containing `/usr/lib/libSystem.B.dylib`. A header alone fails verification. Full LTO uses `llvm-link` when available and falls back to Clang with `-flto=full`.
- **`allowCrt` propagation** applies when setting `"allowCrt": true` in the root `lml.json` OR in any resolved dependency's `lml-pkg.json` (including target-specific overrides).
- **Dynamic Linux startup** uses Clang when `allowCrt` applies or the merged `libs` list is nonempty. The default entry is `i32 @main(i32 %argc, ptr %argv, ptr %envp)`. The CRT defines `_start`, so an explicit `_start` entry is rejected. Programs using `lml/core` command-line or environment helpers should call `@lml_linux_save_startup(i64 %argc, ptr %argv, ptr %envp)` at startup.

### Build paths and cache validity

Generated directories, objects, resources, runners, output paths (including `--out`), and stamp files must remain inside the project. Use relative output paths. Compilation publishes objects by renaming per-job temporary files. Object keys include source and profile content hashes, code generation settings, Clang version, native CPU expansion when requested, and macOS `SDKROOT`. A link cache hit also requires a matching output digest. The 64-bit hashes detect stale data and do not authenticate artifacts. Windows resources are compiled afresh so changes to included icons and headers take effect.

The driver normally writes `<output>.link.stamp` beside the executable. Long generated names use a compact `.lml-<hash>` prefix to leave space for staging suffixes within the filesystem component limit. The executable keeps its requested name, and the stamp records the full output path. Windows self-rebuilds still require room for the fixed `.lml-previous` suffix.

## LLVM 23+ Compatibility Rules (`lml lint`)

`lml` targets **LLVM/Clang 23+** exclusively (no LLVM 18 backward compatibility). `lml lint` enforces:

1. **Exact & valid LLVM 23 `float` literals**: Every `float` constant must be one of:
   - a finite exact dyadic decimal (`0.0`, `1.0`, `5.000000e-01`, `1.250000e+00`, with `|exp10| <= 300`),
   - a deprecated (accepted for diagnostics; do not emit) exact 64-bit IEEE-754 double-encoded hex literal (`0x` + 16 hex digits) that is representable in `float` (round-tripping identically via `fptrunc` + `fpext`, or IEEE-754 Inf/NaN with zero lower 29 bits),
   - an LLVM 23 raw 32-bit float hex literal (`f0x` + exactly 8 lowercase/uppercase hex digits, e.g. `f0x400CCCCD`),
   - an exact IEEE-754 binary32 C99-style hex float (`[+-]?0x<hex>.<hex>*[pP][+-]?<dec>`, e.g. `0x1.8p+0`, `0x1.fffffep+127`, `0x1.0p-149`), or
   - a valid LLVM 23 signed special float literal (`+inf`, `-inf`, `+qnan`, `-qnan`, `+nan(0x<hex>)`, `-nan(0x<hex>)`, `+snan(0x<hex>)`, `-snan(0x<hex>)`).
   Use native-width `f0x` for new bit constants: 8 digits for `float`, 16 for `double`. The exactness lint targets `float`; use `opt -passes=verify` for full type checking.

   Vector element delimiters (`>`, `,`), tabs after `float`, balanced `(...)` payloads, and multiline function headers are handled natively.
2. **Entry-block `alloca` only**: All `alloca` instructions must appear in the function's `entry:` basic block (only real `alloca` opcodes are flagged; SSA names like `%alloca` and string constants are ignored).
3. **No deprecated pre-LLVM-23 attributes**:
   - Rejects `nocapture` on `define`/`declare` headers -> use `captures(none)`.
   - Rejects function-level `readonly`, `readnone`, `writeonly` on `define`/`declare` headers (after the parameter list `)`) and in `attributes #N = { ... }` groups -> use `memory(read)`, `memory(none)`, `memory(write)`. (Parameter-level `ptr readonly` / `ptr writeonly` remain valid LLVM 23 parameter attributes.)
4. **No removed pre-LLVM-23 intrinsics or types**:
   - Rejects `@llvm.convert.to.fp16` -> use `fptrunc` to `half` + `bitcast` to `i16`.
   - Rejects `@llvm.convert.from.fp16` -> use `bitcast` `i16` to `half` + `fpext`.
   - Rejects `x86_mmx` -> use `<N x iM>` vector types.

## Manifest Formats

### Project Manifest (`lml.json`) & Package Manifest (`lml-pkg.json`)

- **Top-level fields**: apply to all targets (`name`, `version`, `entry`, `subsystem`, `rc`, `out`, `allowCrt`, `optLevel`, `cpu`, `lto`, `profile`, `platforms`, `sources`, `testSources`, `testExclude`, `libs`, `winLibs`, `dependencies`, `devDependencies`).
- **`platforms` tags**: accepts both OS tags (`"windows"`, `"linux"`, `"macos"`) and OS-arch tags (`"windows-x86_64"`, `"windows-aarch64"`, `"linux-x86_64"`, `"linux-aarch64"`, `"macos-aarch64"`, plus shorthand aliases `"windows-x64"`, `"windows-arm64"`, `"linux-x64"`, `"linux-arm64"`, `"macos-arm64"`). Enforced for both the root project manifest and every resolved dependency.
- **`targets` override precedence**: `"targets"` merges overrides in deterministic order **`top-level` < `<os>` < `<os>-<arch>`** regardless of JSON key ordering (`sources`, `testSources`, `testExclude`, `libs`, `winLibs`, `entry`, `out`, `optLevel`, `cpu`, `lto`, `profile`, `rc`, `subsystem`, `allowCrt`, `dependencies`, `devDependencies`).
- **Optimization** supports `Oz` (default), `O0`, `O1`, `O2`, and `O3`. The `lto` field selects `full` (default) or `thin`. ThinLTO uses isolated object directories and linker caches.
- **CPU selection** uses Clang's `-march` or `-mcpu`. LTO forwards the model through `-plugin-opt=mcpu=<model>` on Linux or `/mllvm:-mcpu=<model>` on Windows. AArch64 feature suffixes are passed separately as `-mattr`. Cross-architecture builds reject `--cpu native` and `--native`.
- **Sample profiles** use `-fprofile-sample-use=<path>` and the linker's LTO profile option. A manifest `profile` path must stay inside the project root.

```json
{
  "name": "my-app",
  "version": "0.1.0",
  "platforms": ["windows", "linux", "macos"],
  "sources": ["src/app.ll"],
  "dependencies": {
    "lml/core": "github:lml-pkg/lml-std@main#core",
    "lml/json": "github:lml-pkg/lml-std@main#json"
  },
  "devDependencies": {
    "lml/test": "github:lml-pkg/lml-std@main#test"
  },
  "targets": {
    "windows": {
      "subsystem": "console",
      "entry": "mainCRTStartup",
      "out": "build/my-app.exe",
      "sources": ["src/entry_win.ll"],
      "winLibs": ["kernel32.lib"]
    },
    "linux": {
      "entry": "_start",
      "out": "build/my-app",
      "sources": ["src/entry_linux.ll"]
    },
    "macos": {
      "entry": "main",
      "out": "build/my-app",
      "sources": ["src/entry_macos.ll"]
    }
  }
}
```

### Lockfile and dependency edits

Git pins support full 40-character SHA-1 and 64-character SHA-256 hexadecimal IDs. The lock entry stores name, spec, path, and commit in that order. The 68-byte commit field includes room for the terminating NUL. Bootstrap checks out the pinned `lml-std` revision when managing `build/std`. An explicit local standard library or a sibling checkout takes precedence.

`add` and `remove` edit the top-level manifest in memory, reapply target overrides, check root platform support, and resolve before publishing. Each file is replaced atomically. If lockfile replacement fails, the CLI attempts to restore the original manifest bytes. An interruption between replacements can still leave the pair out of sync.

### Supported Dependency Specs & Security Rules

- `path:<relative-or-absolute-dir>`: Local directory containing `lml-pkg.json` (resolved relative to the declaring manifest).
- `github:<owner>/<repo>[@<ref>][#<subpath>]`: Cloned bare into `~/.lml/cache/<sanitized>_<hash64>` (`%USERPROFILE%\.lml\cache\` on Windows) with atomic staging, pinned to a verified 40/64-char hex commit SHA in `lml.lock`, and checked out atomically into `~/.lml/store/<sha>`.
- `git:<url>[@<ref>][#<subpath>]`: Same caching, SHA pinning, and atomic checkout for `https://`, `http://`, `ssh://`, `git://`, or SCP-style `git@host:org/repo` remotes (`file://` and `ext::` transports are rejected, and all git/compiler/linker commands execute via direct `argv` arrays without shell interpolation).
- **Path confinement & flag allowlists**: `#subpath` and package `sources` must stay strictly inside the package root (rejecting `..`, absolute paths, drive letters, and symlink escapes). Manifest `libs`/`winLibs`, `entry`, and `cpu` values are strictly allowlisted before compiler/linker invocation.
