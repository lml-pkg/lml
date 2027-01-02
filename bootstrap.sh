#!/usr/bin/env bash
# bootstrap.sh -- Minimal one-time bootstrap to build build/lml on:
#   - Linux (x86_64 or aarch64): static ELF via direct kernel syscalls
#   - macOS (arm64):             Mach-O linking /usr/lib/libSystem.B.dylib
# Discovers lml-pkg/lml-std via $LML_STD_DIR / ../lml-std / ../std, or clones
# https://github.com/lml-pkg/lml-std.git into build/std.

# Keep the documented "sh ./bootstrap.sh" invocation working under dash.
if [ -z "${BASH_VERSION:-}" ]; then exec bash "$0" "$@"; fi
set -euo pipefail

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
PARENT_DIR=$(dirname -- "$ROOT_DIR")

OS=$(uname -s)
ARCH=$(uname -m)

case "$OS" in
  Linux)
    case "$ARCH" in
      x86_64|amd64)
        TRIPLE="x86_64-unknown-linux-gnu"
        CORE_OS="core/core_linux.ll"
        CORE_ARCH="core/core_linux_x64.ll"
        CLI_OS="cli/os_linux.ll"
        CLI_ARCH="cli/os_linux_x64.ll"
        ;;
      aarch64|arm64)
        TRIPLE="aarch64-unknown-linux-gnu"
        CORE_OS="core/core_linux.ll"
        CORE_ARCH="core/core_linux_arm64.ll"
        CLI_OS="cli/os_linux.ll"
        CLI_ARCH="cli/os_linux_arm64.ll"
        ;;
      *)
        echo "bootstrap: unsupported Linux architecture: $ARCH" >&2
        exit 1
        ;;
    esac
    FS_OS="fs/fs_linux.ll"
    THREAD_OS="thread/thread_linux.ll"
    PROCESS_OS="process/run_linux.ll"
    set -- clang llvm-readobj
    ;;
  Darwin)
    case "$ARCH" in
      arm64|aarch64)
        TRIPLE="arm64-apple-macos11"
        CORE_OS="core/core_macos.ll"
        CORE_ARCH="core/core_macos_arm64.ll"
        CLI_OS="cli/os_macos.ll"
        CLI_ARCH="cli/os_macos_arm64.ll"
        ;;
      *)
        echo "bootstrap: unsupported macOS architecture: $ARCH" >&2
        exit 1
        ;;
    esac
    FS_OS="fs/fs_macos.ll"
    THREAD_OS="thread/thread_macos.ll"
    PROCESS_OS="process/run_macos.ll"
    set -- clang otool
    ;;
  *)
    echo "bootstrap: unsupported OS: $OS (use bootstrap.ps1 on Windows)" >&2
    exit 1
    ;;
esac

for tool in "$@"; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "bootstrap: required tool not found in PATH: $tool" >&2
    exit 1
  fi
done

CLANG_VERSION=$(clang --version)
CLANG_MAJOR=$(printf '%s\n' "$CLANG_VERSION" | awk '/clang version [0-9]+/ { sub(/^.*clang version /, ""); split($0, v, /[.]/); print v[1]; exit }')
if ! [ "$CLANG_MAJOR" -ge 23 ] 2>/dev/null; then
  echo "bootstrap: Clang 23 or newer required ($CLANG_VERSION)" >&2
  exit 1
fi

STD_DIR=""
for cand in "${LML_STD_DIR:-}" "$PARENT_DIR/lml-std" "$PARENT_DIR/std"; do
  if [ -n "$cand" ] && [ -f "$cand/core/core.ll" ]; then
    STD_DIR=$(CDPATH= cd -- "$cand" && pwd)
    break
  fi
done

if [ -z "$STD_DIR" ]; then
  STD_DIR="$ROOT_DIR/build/std"
  PIN=$(python3 - "$ROOT_DIR/lml.lock" <<'PYTHON'
import json, re, sys
with open(sys.argv[1], encoding="utf-8") as f:
    packages = json.load(f)["packages"]
pins = {packages[name]["commit"] for name in ("lml/core", "lml/json", "lml/fs", "lml/cli", "lml/collections", "lml/thread", "lml/process")}
if len(pins) != 1 or not re.fullmatch(r"[0-9a-fA-F]{40}(?:[0-9a-fA-F]{24})?", next(iter(pins))):
    sys.exit("bootstrap: missing or inconsistent lml-std commit in lml.lock")
print(pins.pop().lower())
PYTHON
)
  if [ ! -d "$STD_DIR/.git" ]; then
    mkdir -p "$ROOT_DIR/build"
    git clone --no-checkout https://github.com/lml-pkg/lml-std.git "$STD_DIR"
  else
    CHANGES=$(git -C "$STD_DIR" status --porcelain)
    if [ -n "$CHANGES" ]; then
      echo "bootstrap: expected a clean build/std checkout" >&2
      exit 1
    fi
  fi
  if ! git -C "$STD_DIR" cat-file -e "$PIN^{commit}" 2>/dev/null; then
    git -C "$STD_DIR" fetch --depth 1 origin "$PIN"
  fi
  git -C "$STD_DIR" checkout --detach "$PIN"
  test "$(git -C "$STD_DIR" rev-parse HEAD)" = "$PIN"
  CHANGES=$(git -C "$STD_DIR" status --porcelain)
  if [ -n "$CHANGES" ]; then
    echo "bootstrap: expected a clean build/std checkout" >&2
    exit 1
  fi
fi
if [ -e "$STD_DIR/.git" ]; then
  STD_REV=$(git -C "$STD_DIR" rev-parse HEAD)
  echo "  [std]  $STD_DIR ($STD_REV)"
fi

OBJ_DIR="$ROOT_DIR/build/bootstrap-obj"
OUT_BIN="$ROOT_DIR/build/lml"
mkdir -p "$OBJ_DIR"

# Bootstrap the standard library modules used by the driver before its own IR.
set -- "$STD_DIR/core/core.ll" \
  "$STD_DIR/core/fmt.ll" "$STD_DIR/core/arena.ll" \
  "$STD_DIR/core/hash.ll" "$STD_DIR/core/rng.ll" \
  "$STD_DIR/core/slice.ll" "$STD_DIR/core/strings.ll" \
  "$STD_DIR/$CORE_OS" "$STD_DIR/$CORE_ARCH"
if [ "$OS" = Linux ]; then
  set -- "$@" "$STD_DIR/core/io_linux_${CORE_ARCH##*_}"
fi
set -- "$@" \
  "$STD_DIR/json/json.ll" \
  "$STD_DIR/fs/path.ll" "$STD_DIR/fs/metadata.ll" "$STD_DIR/fs/stream.ll" \
  "$STD_DIR/fs/atomic.ll" "$STD_DIR/$FS_OS" "$STD_DIR/fs/atomic_posix.ll" \
  "$STD_DIR/fs/pipe_posix.ll" "$STD_DIR/fs/path_posix.ll" \
  "$STD_DIR/cli/cli.ll" "$STD_DIR/cli/argv.ll" \
  "$STD_DIR/collections/vec.ll" "$STD_DIR/collections/collections.ll" \
  "$STD_DIR/$THREAD_OS"
if [ "$OS" = Linux ]; then
  set -- "$@" "$STD_DIR/thread/thread_linux_${CORE_ARCH##*_}"
fi
set -- "$@" \
  "$STD_DIR/process/command.ll" "$STD_DIR/process/command_posix.ll" \
  "$STD_DIR/$PROCESS_OS" \
  "$ROOT_DIR/cli/os_common.ll" \
  "$ROOT_DIR/cli/options.ll" \
  "$ROOT_DIR/cli/manifest_lock.ll" \
  "$ROOT_DIR/cli/lint_decls.ll" \
  "$ROOT_DIR/cli/cli_main.ll" \
  "$ROOT_DIR/cli/os_posix.ll" \
  "$ROOT_DIR/$CLI_OS" \
  "$ROOT_DIR/$CLI_ARCH"

# Compile each source to bitcode, rotating compiled .bc paths into positional parameters.
IDX=0
SRC_COUNT=$#
while [ "$IDX" -lt "$SRC_COUNT" ]; do
  src=$1
  shift
  base=$(basename -- "$src" .ll)
  bc="$OBJ_DIR/${IDX}_${base}.bc"
  echo "  [cc]   $src"
  clang -target "$TRIPLE" -Oz -flto -fno-stack-protector -Wno-override-module -c "$src" -o "$bc"
  set -- "$@" "$bc"
  IDX=$((IDX + 1))
done

echo "  [link] build/lml ($TRIPLE)"
if [ "$OS" = "Darwin" ]; then
  MACOS_SDK="${SDKROOT:-}"
  if [ -z "$MACOS_SDK" ] && command -v xcrun >/dev/null 2>&1; then
    MACOS_SDK=$(xcrun --show-sdk-path 2>/dev/null || true)
  fi
  CLANG_PATH=$(command -v clang)
  CLANG_DIR=$(dirname -- "$CLANG_PATH")
  LLVM_LINK=""
  if [ -x "$CLANG_DIR/llvm-link" ]; then
    LLVM_LINK="$CLANG_DIR/llvm-link"
  elif command -v llvm-link >/dev/null 2>&1; then
    LLVM_LINK=$(command -v llvm-link)
  fi
  if [ -n "$LLVM_LINK" ]; then
    COMB_BC="$OBJ_DIR/combined.bc"
    COMB_O="$OBJ_DIR/combined.o"
    "$LLVM_LINK" -o "$COMB_BC" "$@"
    clang -target "$TRIPLE" -Oz -fno-stack-protector -Wno-override-module -c "$COMB_BC" -o "$COMB_O"
    rm -f "$COMB_BC"
    if [ -n "$MACOS_SDK" ]; then
      clang -target "$TRIPLE" -isysroot "$MACOS_SDK" -nostdlib -Wl,-dead_strip -Wl,-e,_main -o "$OUT_BIN" "$COMB_O" -lSystem
    else
      clang -target "$TRIPLE" -nostdlib -Wl,-dead_strip -Wl,-e,_main -o "$OUT_BIN" "$COMB_O" -lSystem
    fi
    rm -f "$COMB_O"
  else
    if [ -n "$MACOS_SDK" ]; then
      clang -target "$TRIPLE" -Oz -flto=full -isysroot "$MACOS_SDK" -nostdlib -Wl,-dead_strip -Wl,-e,_main -o "$OUT_BIN" "$@" -lSystem
    else
      clang -target "$TRIPLE" -Oz -flto=full -nostdlib -Wl,-dead_strip -Wl,-e,_main -o "$OUT_BIN" "$@" -lSystem
    fi
  fi

  # Fail-closed libSystem.B.dylib-only verification
  if ! RAW_OUT=$(otool -L "$OUT_BIN"); then
    rm -f "$OUT_BIN"
    echo "ERROR: otool -L verification failed!" >&2
    exit 1
  fi
  if ! printf '%s\n' "$RAW_OUT" | awk '
    NR == 1 { if ($0 !~ /^.+:[[:space:]]*$/) exit 1; next }
    /^[[:space:]]*$/ { next }
    $1 != "/usr/lib/libSystem.B.dylib" { exit 1 }
    NF > 1 && $0 !~ / \(compatibility version [0-9.]+, current version [0-9.]+\)[[:space:]]*$/ { exit 1 }
    { seen++ }
    END { if (!seen) exit 1 }
  '; then
    rm -f "$OUT_BIN"
    echo "ERROR: invalid or forbidden Mach-O dependencies" >&2
    exit 1
  fi
  SIZE=$(wc -c < "$OUT_BIN" | tr -d ' ')
  echo "bootstrap: built build/lml ($SIZE bytes, libSystem-only OK)"
else
  if command -v ld.lld >/dev/null 2>&1; then
    ld.lld -static --gc-sections --fatal-warnings --icf=safe --strip-all -z noseparate-code --build-id=none -e _start -o "$OUT_BIN" "$@"
  else
    clang -target "$TRIPLE" -nostdlib -static -Oz -flto -Wl,--fatal-warnings,--gc-sections,-s,-z,noseparate-code,--build-id=none -Wl,-e,_start -o "$OUT_BIN" "$@"
  fi

  # Fail-closed zero-libc verification: require empty NeededLibraries [ ] section
  if ! RAW_OUT=$(llvm-readobj --file-headers --program-headers --needed-libs "$OUT_BIN"); then
    rm -f "$OUT_BIN"
    echo "ERROR: llvm-readobj --file-headers --program-headers --needed-libs verification failed!" >&2
    exit 1
  fi
  if ! printf '%s\n' "$RAW_OUT" | awk '
    { gsub(/^[[:space:]]+|[[:space:]]+$/, "") }
    !length { next }
    /^Type: PT_INTERP/ || length > 511 { exit 1 }
    inside { if ($0 != "]") exit 1; inside = 0; next }
    sections { exit 1 }
    /^File: .+/ { file++ }
    /^Format: elf64-(x86-64|littleaarch64)$/ { elf++ }
    /^Type: Executable \(0x2\)$/ { exe++ }
    /^Entry: 0x[0-9A-Fa-f]+$/ && $2 !~ /^0x0+$/ { entry++ }
    /^ProgramHeaders \[$/ { headers++; program = 1; next }
    program && /^Flags \[/ { flags = 1; next }
    program && /^Type: PT_LOAD / { load++ }
    program && $0 == "]" { if (flags) flags = 0; else program = 0 }
    /^NeededLibraries/ {
      if (++sections != 1 || program) exit 1
      if ($0 == "NeededLibraries [") inside = 1
      else if ($0 !~ /^NeededLibraries \[[[:space:]]*\]$/) exit 1
      next
    }
    END {
      if (file != 1 || elf != 1 || exe != 1 || entry != 1 || headers != 1 || !load ||
          program || inside || sections != 1) exit 1
    }
  '; then
    rm -f "$OUT_BIN"
    echo "ERROR: build/lml failed zero-libc verification" >&2
    exit 1
  fi
  SIZE=$(wc -c < "$OUT_BIN" | tr -d ' ')
  echo "bootstrap: built build/lml ($SIZE bytes, zero-libc OK)"
fi
