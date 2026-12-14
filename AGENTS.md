# lml Project Rules (AGENTS.md)

## Target Toolchain: LLVM / Clang 23+ Only

- All `.ll` modules in this repository target **LLVM/Clang 23+** exclusively. Do **not** maintain backward compatibility with LLVM 18–22.
- Prefer modern LLVM 23 IR idioms:
  - Use `memory(none)`, `memory(read)`, `memory(write)`, `memory(argmem: ...)` on function definitions/declarations instead of deprecated `readnone`, `readonly`, `writeonly` function attributes.
  - Use `captures(none)` instead of deprecated `nocapture` on pointer parameters.
  - Use `poison` instead of `undef` for uninitialized/placeholder values.
  - Never use removed pre-LLVM-23 intrinsics (`@llvm.convert.to.fp16`, `@llvm.convert.from.fp16`) or removed types (`x86_mmx`).
  - Keep all `alloca` instructions in the `entry:` basic block.
  - Write `float` constants using exact dyadic decimals, valid `0x<16 hex>`, LLVM 23 `f0x<8 hex>`, exact C99 hex floats (`0x...p...`), or LLVM 23 signed specials (`+inf`/`-inf`/`+qnan`/`-qnan`/`+nan(0x...)`/`+snan(0x...)`).
- Portable `.ll` modules must omit hardcoded `target datalayout` and `target triple` headers so `lml` can cross-compile across all 6 supported targets (`windows-x64`, `windows-arm64`, `linux-x64`, `linux-arm64`, `macos-arm64`, `macos-x64`).

## Verification Checklist

Before finishing any IR or CLI change, put LLVM 23 (`~/.local/llvm-23/bin` on Linux, Homebrew `llvm` on macOS, or `C:\llvm-23\bin` on Windows) first on `PATH` and run:

1. `sh ./bootstrap.sh` (or `.\bootstrap.ps1` on Windows)
2. `./build/lml lint` (must pass with `0 errs`)
3. `./build/lml test --rebuild` and `./build/lml test --opt O2 --rebuild`
4. `./build/lml build --rebuild`
5. `opt -passes=verify -disable-output` and `clang -x ir -O2 -Wno-override-module -c -target <triple>` across all applicable target triples for all `.ll` modules.
