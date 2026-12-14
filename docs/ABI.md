# lml Manifest, Target & Zero-CRT Conventions

This document defines the target contract, manifest schemas, security invariants, and LLVM IR linting rules enforced by [`lml-pkg/lml`](https://github.com/lml-pkg/lml). Standard library package layouts live in [`lml-pkg/lml-std`](https://github.com/lml-pkg/lml-std).

## Targets & Linking Contract

Portable `.ll` modules omit hardcoded `target datalayout` and `target triple` headers; `lml` passes `-target <triple> -Wno-override-module` to `clang` for the active build target:

| Target | Triple | Linker | Runtime Contract | Verification (Fail-Closed) |
|---|---|---|---|---|
| `windows-x64` | `x86_64-pc-windows-msvc` | `lld-link /MACHINE:X64 /NODEFAULTLIB` | Win32 system DLLs only (`KERNEL32.dll` minimum) | `llvm-readobj --coff-imports` scans `Name:` entries and rejects `ucrt*`, `vcruntime*`, `msvcrt*`, `msvcr*`, `msvcp*`, `concrt*`, `api-ms-win-crt*` |
| `windows-arm64` | `aarch64-pc-windows-msvc` | `lld-link /MACHINE:ARM64 /NODEFAULTLIB` | Win32 system DLLs only (`KERNEL32.dll` minimum; custom ARM64 `__chkstk`) | `llvm-readobj --coff-imports` scans `Name:` entries and rejects `ucrt*`, `vcruntime*`, `msvcrt*`, `msvcr*`, `msvcp*`, `concrt*`, `api-ms-win-crt*` |
| `linux-x64` | `x86_64-unknown-linux-gnu` | `ld.lld -static` (fallback `clang -nostdlib -static`) | Direct Linux kernel `syscall` (zero libc, zero dynamic loader) | `llvm-readobj --needed-libs` requires an empty `NeededLibraries []` section (zero `DT_NEEDED` entries) |
| `linux-arm64` | `aarch64-unknown-linux-gnu` | `ld.lld -static` (fallback `clang -nostdlib -static`) | Direct Linux kernel `svc #0` (zero libc, zero dynamic loader) | `llvm-readobj --needed-libs` requires an empty `NeededLibraries []` section (zero `DT_NEEDED` entries) |
| `macos-arm64` | `arm64-apple-macos11` | `clang -nostdlib -Wl,-dead_strip -lSystem` | `/usr/lib/libSystem.B.dylib` only (macOS blocks raw user syscalls) | `otool -L` (fallback `llvm-objdump --macho --dylibs-used`) allows `/usr/lib/libSystem.B.dylib` only (plus `/System/Library/Frameworks/*` and `/usr/lib/libobjc.*` when explicit `libs` are declared) and rejects `libc++`, `libstdc++`, `libgcc`, `/opt/homebrew`, `/usr/local`, `libswift` |
| `macos-x64` | `x86_64-apple-macos11` | `clang -nostdlib -Wl,-dead_strip -lSystem` | `/usr/lib/libSystem.B.dylib` only (64-bit `$INODE64` ABI) | `otool -L` (fallback `llvm-objdump --macho --dylibs-used`) enforces the same Mach-O allowlist/denylist |

### Fail-Closed Verification & `allowCrt` Propagation

- Zero-CRT verification is **fail-closed**: if the verification tool (`llvm-readobj`, or `otool`/`llvm-objdump` on macOS) is missing, exits non-zero, or returns malformed output, `lml build` deletes the staged binary and fails with exit code `1`. Verification is skipped only when `--no-check` is passed, `allowCrt: true` applies, or Linux links dynamically.
- **`allowCrt` propagation**: setting `"allowCrt": true` in the root `lml.json` OR in any resolved dependency's `lml-pkg.json` (including target-specific overrides) propagates to the active build and test binary.
- **Dynamic Linux startup contract**: on Linux, whenever propagated `allowCrt` is `true` OR any `"libs"` entries are present, `lml` links dynamically via `clang` (instead of static zero-libc `ld.lld -static`) and defaults the entry point to `main` (standard C `i32 @main(i32 %argc, ptr %argv, ptr %envp)` ABI) rather than raw `_start`. Dynamic Linux binaries using `lml/core` command-line / environment helpers should invoke `@lml_linux_save_startup(i64 %argc, ptr %argv, ptr %envp)` at startup in `@main`.

## LLVM 23+ Compatibility Rules (`lml lint`)

`lml` targets **LLVM/Clang 23+** exclusively (no LLVM 18 backward compatibility). `lml lint` enforces:

1. **Exact & valid LLVM 23 `float` literals**: Every `float` constant must be one of:
   - a finite exact dyadic decimal (`0.0`, `1.0`, `5.000000e-01`, `1.250000e+00`, with `|exp10| <= 300`),
   - an exact 64-bit IEEE-754 double-encoded hex literal (`0x` + 16 hex digits) that is representable in `float` (round-tripping identically via `fptrunc` + `fpext`, or IEEE-754 Inf/NaN with zero lower 29 bits),
   - an LLVM 23 raw 32-bit float hex literal (`f0x` + exactly 8 lowercase/uppercase hex digits, e.g. `f0x400CCCCD`),
   - an exact IEEE-754 binary32 C99-style hex float (`[+-]?0x<hex>.<hex>*[pP][+-]?<dec>`, e.g. `0x1.8p+0`, `0x1.fffffep+127`, `0x1.0p-149`), or
   - a valid LLVM 23 signed special float literal (`+inf`, `-inf`, `+qnan`, `-qnan`, `+nan(0x<hex>)`, `-nan(0x<hex>)`, `+snan(0x<hex>)`, `-snan(0x<hex>)`).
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
- **`platforms` tags**: accepts both OS tags (`"windows"`, `"linux"`, `"macos"`) and OS-arch tags (`"windows-x86_64"`, `"windows-aarch64"`, `"linux-x86_64"`, `"linux-aarch64"`, `"macos-aarch64"`, `"macos-x86_64"`, plus shorthand aliases `"windows-x64"`, `"windows-arm64"`, `"linux-x64"`, `"linux-arm64"`, `"macos-arm64"`, `"macos-x64"`). Enforced for both the root project manifest and every resolved dependency.
- **`targets` override precedence**: `"targets"` merges overrides in deterministic order **`top-level` < `<os>` < `<os>-<arch>`** regardless of JSON key ordering (`sources`, `testSources`, `testExclude`, `libs`, `winLibs`, `entry`, `out`, `optLevel`, `cpu`, `lto`, `profile`, `rc`, `subsystem`, `allowCrt`, `dependencies`, `devDependencies`).
- **Code generation**: `"optLevel"` (`"Oz"` default, `"O0"`, `"O1"`, `"O2"`, `"O3"`), `"cpu"` (`"native"` or a Clang `-march`/`-mcpu` target; propagated directly to `ld.lld` via `-plugin-opt=mcpu=<cpu>` on Linux and to `lld-link` via `/mllvm:-mcpu=<cpu>` on Windows), `"lto"` (`"full"` default or `"thin"`, emitting `-flto=thin` with isolated `-thin` object subdirs and linker ThinLTO caches), and `"profile"` (AutoFDO / Sample-PGO profile path passed via `-fprofile-sample-use=<path>` and linker LTO profile options, confined inside the project root when declared in `lml.json`). `--cpu native` / `--native` is rejected when cross-compiling to a different architecture.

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

### Supported Dependency Specs & Security Rules

- `path:<relative-or-absolute-dir>`: Local directory containing `lml-pkg.json` (resolved relative to the declaring manifest).
- `github:<owner>/<repo>[@<ref>][#<subpath>]`: Cloned bare into `~/.lml/cache/<sanitized>_<hash64>` (`%USERPROFILE%\.lml\cache\` on Windows) with atomic staging, pinned to a verified 40/64-char hex commit SHA in `lml.lock`, and checked out atomically into `~/.lml/store/<sha>`.
- `git:<url>[@<ref>][#<subpath>]`: Same caching, SHA pinning, and atomic checkout for `https://`, `http://`, `ssh://`, `git://`, or SCP-style `git@host:org/repo` remotes (`file://` and `ext::` transports are rejected, and all git/compiler/linker commands execute via direct `argv` arrays without shell interpolation).
- **Path confinement & flag allowlists**: `#subpath` and package `sources` must stay strictly inside the package root (rejecting `..`, absolute paths, drive letters, and symlink escapes). Manifest `libs`/`winLibs`, `entry`, and `cpu` values are strictly allowlisted before compiler/linker invocation.
