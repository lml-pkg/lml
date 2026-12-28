# lml

Cross-platform zero-CRT / zero-libc LLVM IR package manager, build tool, and linter — written in pure LLVM IR.

Standard library packages live in [**`lml-pkg/lml-std`**](https://github.com/lml-pkg/lml-std).

The CLI uses `lml/core`, `lml/json`, `lml/fs`, `lml/cli`, `lml/collections`,
`lml/thread` and `lml/process` from a single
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
lml lint --abi [--dev] [--target <t>]         Check signatures and named type layouts
lml lint --duplicates [--dev] [--target <t>]  Report duplicate IR bodies (advisory)
lml decls --check [path]                      Check marked shared declaration blocks
lml decls --sync [path]                       Refresh marked blocks from lml.shared.ll
lml decls [-o file] [--dev] [--target <t>]    Emit %struct.* and declare signatures
lml doc [-o file] [--dev] [--target <t>]      Write a dependency API reference (Markdown)
lml clean                                     Remove build/ artifacts
lml version                                   Print version & host target
```

`--target`: `windows-x64`, `windows-arm64`, `linux-x64`, `linux-arm64`, `macos-arm64`.

Projects sharing a home directory can install dependencies concurrently.
For each Git repository, lml waits for other cache writers before fetching or
restoring a revision. Installed pins remain available offline without waiting.
The OS releases the lock when the process exits. Leave the files under
`.lml/locks/` in place so that all installers use the same lock.

`build` and `test` compile independent sources concurrently on Linux,
macOS and Windows. The default job limit is the online CPU count (at most
16), restricted to the current thread's affinity group on Windows. Use `-j 1`
for serial builds or `-j N` to allow up to 64 compiler processes. A failed compile stops new work and the driver waits for all
outstanding jobs before returning. Linking runs after compilation succeeds.

`--rebuild` also bypasses the linker’s ThinLTO cache. Since object hashes
cannot track files read by the assembler, sources containing `.incbin` or
`.include` are always recompiled and disable ThinLTO cache reuse for that link.
This conservative check includes LLVM hex escapes and may also match comments.
For other implicit inputs, use `--rebuild` after changing them.

### Windows builds

Set `LML_WINSDK_DIR` to the absolute SDK root (containing `Lib` and `bin`)
to override detection. Otherwise the bootstrap and CLI use `WindowsSdkDir`,
then the installed `KitsRoot10` registry value, then the standard location
under `ProgramFiles(x86)`. An invalid explicit root is an error.

Cross-building the CLI itself must not overwrite the running host. Use e.g.
`build\lml.exe build --target windows-arm64 --out build\lml-arm64.exe`.
When Windows keeps the old image mapped during a same-target rebuild, the
next CLI invocation removes its marked `.lml-previous` sibling. On filesystems
without named streams, remove that sibling manually after the process exits.

Long absolute file names are expanded at the Windows API boundary, and large
COFF links use temporary response files. The working directory still has to
fit the launching process's Windows limit; CLI path buffers are also bounded.

### Project analysis

`lint --abi` and `lint --duplicates` read the build sources for **one target**
(including resolved packages), using the project manifest and lockfile. Use
`--dev` for development dependencies. With `--dev`, a library without explicit
application sources or a `src/` tree uses its target-selected `testSources`.
Run once per target for platform-specific
backends. Normal `lint [path]` remains a file-level IR check.

* `--abi` compares external declarations and definitions, including calling
  conventions, argument and return types, varargs and ABI attributes. Numeric
  calling conventions (e.g. `cc 8` and `fastcc`) and the order of independent
  argument flags are normalized. Explicit `byval` alignment is significant;
  an omitted alignment is not inferred from the target. The check ignores
  local names and optimizer promises such as `captures` and `nonnull`. Conflicting
  concrete layouts of the same named type fail. Numbered types and functions
  such as `%0` and `@0` are local to a module. Quoted names such as `%"0"` and
  `@"0"` are compared across modules. The checker follows forward references
  and compares nested by-value layouts even when a field is declared inline
  in one file and shared by name in another. It does not infer pointee types,
  resolve missing symbols, or check individual call instructions.
* `--duplicates` compares complete token sequences, ignoring whitespace, comments,
  function names and local SSA/label spellings. It prints matching locations without
  failing the build. Review matches; identical bodies need not have identical intent.

### Shared declarations

Keep a non-empty block of ordinary LLVM IR declarations in `lml.shared.ll` at the
project root. Opt a source file in with this pair of lines (at most once per file):

```llvm
; lml:begin shared
; lml:end shared
```

From the same root run `lml decls --sync src` and commit the generated IR.
`lml decls --check src` is read-only and returns nonzero on drift. A path may be
a file or directory; the default is the current directory. Each marker must be on
its own line, without indentation. Sync preflights marker structure across all
selected files, replaces only the marked content with the canonical bytes (adding
a final LF when missing), and leaves matching files alone. Writes are per-file,
not a transaction across the tree. Use plain declarations only and verify the
result with LLVM; no preprocessing is needed at build time.

### Dependency documentation

`lml doc` uses the same manifest, lockfile, target filtering and declaration
conflict checks as `lml decls`. Run it at a project root. Output defaults to
stdout. For example, `lml doc --dev --target linux-x64 -o build/deps.md`
includes development dependencies. It documents functions in resolved dependencies,
not the application's own sources. It omits internal, private and hidden functions,
preserves parameter names and emits only the first matching public definition.
Both `lml decls` and `lml doc` omit unnamed functions such as `@0` and assign
consistent output numbers to module-local types. Quoted identifiers such as
`@"0"` and `%"0"` retain their names.

A package can provide a one-line `; API: ` contract immediately before `define`.
Older packages without the comment still show signatures. For instance:

```llvm
; API: Pass 1/rate, not rate. The return value is a sampled distance.
define float @example_distance(float %u, float %inv_rate) nounwind {
  ; ...
}
```

For module pages covering **all** supported targets, source/test links and
repository checks, see [tools/README.md](tools/README.md).

See [docs/ABI.md](docs/ABI.md) for manifest schemas and conventions.

## License

MIT — see [LICENSE](LICENSE).

[Library reference generation and ABI checks](tools/README.md) are optional maintainer tools.
