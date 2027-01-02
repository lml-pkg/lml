# lml Project Rules (AGENTS.md)

## Target Toolchain: LLVM / Clang 23+ Only

- All `.ll` modules in this repository target **LLVM/Clang 23+** exclusively. Do **not** maintain backward compatibility with LLVM 18–22.
- Prefer modern LLVM 23 IR idioms:
  - Use `memory(none)`, `memory(read)`, `memory(write)`, `memory(argmem: ...)` on function definitions/declarations instead of deprecated `readnone`, `readonly`, `writeonly` function attributes.
  - Use `captures(none)` instead of deprecated `nocapture` on pointer parameters.
  - Use `poison` instead of `undef` for uninitialized/placeholder values.
  - Never use removed pre-LLVM-23 intrinsics (`@llvm.convert.to.fp16`, `@llvm.convert.from.fp16`) or removed types (`x86_mmx`).
  - Keep all `alloca` instructions in the `entry:` basic block.
  - Write `float` constants using exact dyadic decimals, LLVM 23 `f0x<8 hex>`, exact C99 hex floats (`0x...p...`), or LLVM 23 signed specials (`+inf`/`-inf`/`+qnan`/`-qnan`/`+nan(0x...)`/`+snan(0x...)`).
- Portable `.ll` modules must omit hardcoded `target datalayout` and `target triple` headers so `lml` can cross-compile across all 5 supported targets (`windows-x64`, `windows-arm64`, `linux-x64`, `linux-arm64`, `macos-arm64`).

## Intentional Design Invariants (Do Not Revert Without Approval)

- **`cli/os_macos.ll` `cli_dir_is_case_insensitive` fail-closed `0`**: when `pathconf(dir, _PC_CASE_SENSITIVE)` returns `-1` (error/unsupported), returning `0` (treat as case-sensitive) is an intentional fail-closed invariant matching Windows `os_win.ll` and `manifest_lock.ll` `@same_package_path` so distinct paths on unknown or network filesystems are never conflated.
- **`bootstrap.ps1` includes `lml-std/cli/input_win.ll`**: `cli/os_win.ll` directly calls `@lml_cli_env_read` (defined only in `lml-std/cli/input_win.ll` on Windows, whereas `cli/os_posix.ll` uses `@lml_fs_get_env`). Do not remove `cli\input_win.ll` from `bootstrap.ps1` even though `bootstrap.sh` does not link `cli/input_posix.ll`.

## Verification Checklist

Before finishing any IR or CLI change, put LLVM 23 (`~/.local/llvm-23/bin` on Linux, Homebrew `llvm` on macOS, or `C:\llvm-23\bin` on Windows) first on `PATH` and run:

1. `sh ./bootstrap.sh` (or `.\bootstrap.ps1` on Windows)
2. `./build/lml lint` (must pass with `0 errs`)
3. `./build/lml test --rebuild` and `./build/lml test --opt O2 --rebuild`
4. `./build/lml build --rebuild`
5. `opt -passes=verify -disable-output` and `clang -x ir -O2 -Wno-override-module -c -target <triple>` across all applicable target triples for all `.ll` modules.
