#!/usr/bin/env sh
# bootstrap.sh -- Minimal one-time bootstrap to build build/lml on:
#   - Linux (x86_64 or aarch64): static ELF via direct kernel syscalls
#   - macOS (arm64 or x86_64):   Mach-O linking /usr/lib/libSystem.B.dylib
# Discovers lml-pkg/lml-std via $LML_STD_DIR / ../lml-std / ../std, or clones
# https://github.com/lml-pkg/lml-std.git into build/std.

set -eu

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
      x86_64|amd64)
        TRIPLE="x86_64-apple-macos11"
        CORE_OS="core/core_macos.ll"
        CORE_ARCH="core/core_macos_x64.ll"
        CLI_OS="cli/os_macos.ll"
        CLI_ARCH="cli/os_macos_x64.ll"
        ;;
      *)
        echo "bootstrap: unsupported macOS architecture: $ARCH" >&2
        exit 1
        ;;
    esac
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

STD_DIR=""
for cand in "${LML_STD_DIR:-}" "$PARENT_DIR/lml-std" "$PARENT_DIR/std" "$ROOT_DIR/build/std"; do
  if [ -n "$cand" ] && [ -f "$cand/core/core.ll" ]; then
    STD_DIR=$(CDPATH= cd -- "$cand" && pwd)
    break
  fi
done

if [ -z "$STD_DIR" ]; then
  STD_DIR="$ROOT_DIR/build/std"
  echo "  [git]  cloning lml-pkg/lml-std -> build/std"
  mkdir -p "$ROOT_DIR/build"
  git clone --depth 1 https://github.com/lml-pkg/lml-std.git "$STD_DIR"
fi

OBJ_DIR="$ROOT_DIR/build/bootstrap-obj"
OUT_BIN="$ROOT_DIR/build/lml"
mkdir -p "$OBJ_DIR"

# Collect source list in positional parameters to preserve spaces in paths safely.
set -- "$STD_DIR/core/core.ll"
for opt_mod in core/fmt.ll core/arena.ll core/hash.ll core/rng.ll; do
  if [ -f "$STD_DIR/$opt_mod" ]; then
    set -- "$@" "$STD_DIR/$opt_mod"
  fi
done
set -- "$@" \
  "$STD_DIR/$CORE_OS" \
  "$STD_DIR/$CORE_ARCH" \
  "$STD_DIR/json/json.ll" \
  "$ROOT_DIR/cli/os_common.ll" \
  "$ROOT_DIR/$CLI_OS" \
  "$ROOT_DIR/$CLI_ARCH" \
  "$ROOT_DIR/cli/manifest_lock.ll" \
  "$ROOT_DIR/cli/lint_decls.ll" \
  "$ROOT_DIR/cli/cli_main.ll"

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
      clang -target "$TRIPLE" -Oz -isysroot "$MACOS_SDK" -nostdlib -Wl,-dead_strip -Wl,-e,_main -o "$OUT_BIN" "$@" -lSystem
    else
      clang -target "$TRIPLE" -Oz -nostdlib -Wl,-dead_strip -Wl,-e,_main -o "$OUT_BIN" "$@" -lSystem
    fi
  fi

  # Fail-closed libSystem.B.dylib-only verification
  if ! RAW_OUT=$(otool -L "$OUT_BIN"); then
    rm -f "$OUT_BIN"
    echo "ERROR: otool -L verification failed!" >&2
    exit 1
  fi
  BAD_DYLIB=$(printf '%s\n' "$RAW_OUT" | awk '
    NR == 1 {
      if ($0 !~ /:[[:space:]]*$/) { print "UNEXPECTED_HEADER"; exit 0 }
      next
    }
    /^[[:space:]]*$/ { next }
    /:[[:space:]]*$/ { next }
    {
      tok = tolower($1)
      sub(/\(.*/, "", tok)
      if (tok != "/usr/lib/libsystem.b.dylib") {
        print tok
        exit 0
      }
    }
  ')
  if [ -z "$RAW_OUT" ] || [ -n "$BAD_DYLIB" ]; then
    rm -f "$OUT_BIN"
    echo "ERROR: build/lml links forbidden macOS runtime library: ${BAD_DYLIB:-empty output}" >&2
    exit 1
  fi
  SIZE=$(wc -c < "$OUT_BIN" | tr -d ' ')
  echo "bootstrap: built build/lml ($SIZE bytes, libSystem-only OK)"
else
  if command -v ld.lld >/dev/null 2>&1; then
    ld.lld -static --gc-sections --icf=all --strip-all -z noseparate-code --build-id=none -e _start -o "$OUT_BIN" "$@"
  else
    clang -target "$TRIPLE" -nostdlib -static -Oz -flto -Wl,--gc-sections,-s,-z,noseparate-code,--build-id=none -Wl,-e,_start -o "$OUT_BIN" "$@"
  fi

  # Fail-closed zero-libc verification: require empty NeededLibraries [ ] section
  if ! RAW_OUT=$(llvm-readobj --needed-libs "$OUT_BIN"); then
    rm -f "$OUT_BIN"
    echo "ERROR: llvm-readobj --needed-libs verification failed!" >&2
    exit 1
  fi
  VERIFY_RES=$(printf '%s\n' "$RAW_OUT" | awk '
    BEGIN { in_sec = 0; saw_sec = 0; saw_close = 0 }
    {
      line = $0
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
      if (line == "") next
      lo = tolower(line)
      if (!in_sec) {
        if (index(lo, "neededlibraries") == 1) {
          if (lo ~ /^neededlibraries[[:space:]]*\[[[:space:]]*$/) {
            saw_sec = 1
            in_sec = 1
          } else if (lo ~ /^neededlibraries[[:space:]]*\[[[:space:]]*\][[:space:]]*$/) {
            saw_sec = 1
            saw_close = 1
          } else {
            print "FORBIDDEN:" line
            exit 0
          }
        }
        next
      }
      if (line == "]") {
        in_sec = 0
        saw_close = 1
        next
      }
      print "FORBIDDEN:" line
      exit 0
    }
    END {
      if (!saw_sec || !saw_close) print "MISSING_SECTION"
    }
  ')
  if [ -z "$RAW_OUT" ] || [ -n "$VERIFY_RES" ]; then
    rm -f "$OUT_BIN"
    echo "ERROR: build/lml failed zero-libc verification ($VERIFY_RES)!" >&2
    exit 1
  fi
  SIZE=$(wc -c < "$OUT_BIN" | tr -d ' ')
  echo "bootstrap: built build/lml ($SIZE bytes, zero-libc OK)"
fi
