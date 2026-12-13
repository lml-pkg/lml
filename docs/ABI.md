# lml Manifest, Target & Zero-CRT Conventions

This document defines the target contract, manifest schemas, and LLVM IR linting rules enforced by [`lml-pkg/lml`](https://github.com/lml-pkg/lml). Standard library package layouts live in [`lml-pkg/lml-std`](https://github.com/lml-pkg/lml-std).

## Targets & Linking Contract

Portable `.ll` modules omit hardcoded `target datalayout` and `target triple` headers; `lml` passes `-target <triple> -Wno-override-module` to `clang` for the active build target:

| Target | Triple | Linker | Runtime Contract | Verification |
|---|---|---|---|---|
| `windows-x64` | `x86_64-pc-windows-msvc` | `lld-link /MACHINE:X64 /NODEFAULTLIB` | Win32 system DLLs only (`KERNEL32.dll` minimum) | `llvm-readobj --coff-imports` rejects `ucrt*`, `vcruntime*`, `msvcrt*`, `api-ms-win-crt*` |
| `windows-arm64` | `aarch64-pc-windows-msvc` | `lld-link /MACHINE:ARM64 /NODEFAULTLIB` | Win32 system DLLs only (`KERNEL32.dll` minimum; custom ARM64 `__chkstk`) | `llvm-readobj --coff-imports` rejects `ucrt*`, `vcruntime*`, `msvcrt*`, `api-ms-win-crt*` |
| `linux-x64` | `x86_64-unknown-linux-gnu` | `ld.lld -static` | Direct Linux kernel `syscall` (zero libc, zero dynamic loader) | `llvm-readobj --needed-libs` rejects `libc.`, `libstdc++`, `libgcc`, `ld-linux` |
| `linux-arm64` | `aarch64-unknown-linux-gnu` | `ld.lld -static` | Direct Linux kernel `svc #0` (zero libc, zero dynamic loader) | `llvm-readobj --needed-libs` rejects `libc.`, `libstdc++`, `libgcc`, `ld-linux` |
| `macos-arm64` | `arm64-apple-macos11` | `clang -nostdlib -Wl,-dead_strip -lSystem` | `/usr/lib/libSystem.B.dylib` only (macOS blocks raw user syscalls) | `otool -L` rejects `libc++`, `libstdc++`, `libgcc`, `/opt/homebrew`, `/usr/local` |
| `macos-x64` | `x86_64-apple-macos11` | `clang -nostdlib -Wl,-dead_strip -lSystem` | `/usr/lib/libSystem.B.dylib` only (64-bit `$INODE64` ABI) | `otool -L` rejects `libc++`, `libstdc++`, `libgcc`, `/opt/homebrew`, `/usr/local` |

Set `"allowCrt": true` in `lml.json` (or pass `--no-check`) only when intentionally linking a C runtime. On Linux, setting `"allowCrt": true` or declaring shared `"libs"` links dynamically via `clang` instead of static zero-libc `ld.lld -static`.

## LLVM 20+ Compatibility Rules (`lml lint`)

1. **Exact `float` literals**: Every `float` constant must be either an exact dyadic decimal (`0.0`, `1.0`, `5.000000e-01`, `1.250000e+00`, integers) or an exact IEEE-754 hex double literal (`0x...`) whose lower 29 bits are zero.
2. **Entry-block `alloca` only**: All `alloca` instructions must appear in the function's `entry:` basic block.

## Manifest Formats

### Project Manifest (`lml.json`)

Top-level fields apply to all targets; optional `"platforms"` restricts supported OSes (`"windows"`, `"linux"`, `"macos"`), optional `"optLevel"` (`"Oz"` default, `"O0"`, `"O1"`, `"O2"`, `"O3"`) and `"cpu"` (`"native"` or a Clang `-march`/`-mcpu` target) control code generation, and optional `"targets"` merges OS (`"windows"`, `"linux"`, `"macos"`) or OS-arch (`"windows-x86_64"`, `"windows-aarch64"`, `"linux-x86_64"`, `"linux-aarch64"`, `"macos-aarch64"`, `"macos-x86_64"`) overrides (`sources`, `testSources`, `testExclude`, `libs`, `winLibs`, `entry`, `out`, `optLevel`, `cpu`, `rc`, `subsystem`, `dependencies`, `devDependencies`).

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

### Supported Dependency Specs

- `path:<relative-or-absolute-dir>`: Local directory containing `lml-pkg.json` (resolved relative to the declaring manifest).
- `github:<owner>/<repo>[@<ref>][#<subpath>]`: Cloned bare into `~/.lml/cache/` (`%USERPROFILE%\.lml\cache\` on Windows), resolved to a 40-char commit SHA recorded in `lml.lock`, and checked out into `~/.lml/store/<sha>`.
- `git:<url>[@<ref>][#<subpath>]`: Same caching and SHA pinning for any Git remote URL.
