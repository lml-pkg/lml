# lml

Cross-platform zero-CRT / zero-libc LLVM IR package manager, build tool, and linter — written in pure LLVM IR.

Standard library packages live in [**`lml-pkg/lml-std`**](https://github.com/lml-pkg/lml-std).

The CLI uses `lml/core`, `lml/json`, `lml/fs` and `lml/cli` from a single
`lml-std` revision, plus `lml/test` for tests. Bootstrap uses `LML_STD_DIR`
or an adjacent `../lml-std` or `../std` checkout if present. Otherwise it
checks out the pinned revision in `lml.lock` (requires Python 3 on Linux
and macOS). Keep local checkouts in sync with that pin.

## Supported Targets

- **Windows** (`x64`, `arm64`): `/NODEFAULTLIB` via `lld-link` (`KERNEL32.dll` minimum)
- **Linux** (`x86_64`, `aarch64`): static zero-libc ELF via `ld.lld -static` (falls back to `clang -nostdlib -static`; links dynamically via `clang` when `allowCrt: true` or `libs` are set)
- **macOS** (`arm64`): `-nostdlib -lSystem` via LLVM 23 `clang` + Xcode SDK (`/usr/lib/libSystem.B.dylib` only)

## Quick Start

Requires **LLVM 23+** (`clang`, `lld-link`/`ld.lld`, `llvm-readobj`) and `git`.

### Windows (`x64` / `arm64`)
Requires LLVM 23+ (`clang`, `lld-link`, `ld.lld`, `llvm-readobj`), Windows 10/11 SDK, and `git`.

```powershell
.\bootstrap.ps1
.\build\lml.exe lint
.\build\lml.exe test
.\build\lml.exe build
```

### Linux & macOS
Requires LLVM 23+ (`clang`, optional `ld.lld`, `llvm-readobj`) on Linux, or Homebrew LLVM 23+ (`brew install llvm`, prepend `$(brew --prefix llvm)/bin` to `PATH`, and set `SDKROOT=$(xcrun --show-sdk-path)` if needed) + Xcode Command Line Tools (`otool`) on macOS, plus `git`.

```sh
./bootstrap.sh
./build/lml lint
./build/lml test
./build/lml build
```

## Commands

```text
lml init [name] [--windows]                   Scaffold a new project
lml add <name> <spec> [--dev]                 Add dependency (path: / github: / git:)
lml remove <name> [--dev]                     Remove dependency
lml install [--update]                        Resolve dependencies & update lml.lock
lml build [--target <t>|--opt <Oz|O0..O3>|--cpu <c>|--native|--lto <full|thin>|--profile <p>|-j <n>|--debug|--rebuild|--no-check|-o <path>]
                                              Parallel incremental LTO build + runtime check (skips no-op relink)
lml test [--opt <l>|--cpu <c>|--native|--lto <full|thin>|--profile <p>|-j <n>|--debug|--rebuild]
                                              Build & run unit tests
lml lint [path]                               Check LLVM 23 IR rules & entry-only allocas
lml decls [-o file] [--dev] [--target <t>]    Emit %struct.* and declare signatures
lml clean                                     Remove build/ artifacts
lml version                                   Print version & host target
```

`--target`: `windows-x64`, `windows-arm64`, `linux-x64`, `linux-arm64`, `macos-arm64`.

See [docs/ABI.md](docs/ABI.md) for manifest schemas and conventions.

## License

MIT — see [LICENSE](LICENSE).

[Library reference generation and ABI checks](tools/README.md) are optional maintainer tools.
