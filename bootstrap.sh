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
    REQ_TOOLS="clang llvm-readobj"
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
    REQ_TOOLS="clang otool"
    ;;
  *)
    echo "bootstrap: unsupported OS: $OS (use bootstrap.ps1 on Windows)" >&2
    exit 1
    ;;
esac

for tool in $REQ_TOOLS; do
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

SOURCES="
$STD_DIR/core/core.ll
$STD_DIR/$CORE_OS
$STD_DIR/$CORE_ARCH
$STD_DIR/json/json.ll
$ROOT_DIR/cli/os_common.ll
$ROOT_DIR/$CLI_OS
$ROOT_DIR/$CLI_ARCH
$ROOT_DIR/cli/manifest_lock.ll
$ROOT_DIR/cli/lint_decls.ll
$ROOT_DIR/cli/cli_main.ll
"

BCS=""
IDX=0
for src in $SOURCES; do
  base=$(basename "$src" .ll)
  bc="$OBJ_DIR/${IDX}_${base}.bc"
  echo "  [cc]   $src"
  clang -target "$TRIPLE" -Oz -flto -fno-stack-protector -Wno-override-module -c "$src" -o "$bc"
  BCS="$BCS $bc"
  IDX=$((IDX + 1))
done

echo "  [link] build/lml ($TRIPLE)"
if [ "$OS" = "Darwin" ]; then
  # shellcheck disable=SC2086
  clang -target "$TRIPLE" -nostdlib -Wl,-dead_strip -Wl,-e,_main -o "$OUT_BIN" $BCS -lSystem

  # Minimal libSystem.B.dylib-only verification
  LIBS=$(otool -L "$OUT_BIN" | tail -n +2 | tr '[:upper:]' '[:lower:]')
  if printf '%s\n' "$LIBS" | grep -Eq '(libc\+\+|libstdc\+\+|libgcc|/opt/homebrew|/usr/local)'; then
    rm -f "$OUT_BIN"
    echo "ERROR: build/lml links forbidden runtime library!" >&2
    exit 1
  fi
  SIZE=$(wc -c < "$OUT_BIN" | tr -d ' ')
  echo "bootstrap: built build/lml ($SIZE bytes, libSystem-only OK)"
else
  if command -v ld.lld >/dev/null 2>&1; then
    # shellcheck disable=SC2086
    ld.lld -static --gc-sections --icf=all --strip-all -z noseparate-code --build-id=none -e _start -o "$OUT_BIN" $BCS
  else
    # shellcheck disable=SC2086
    clang -target "$TRIPLE" -nostdlib -static -Oz -flto -Wl,--gc-sections,-s,-z,noseparate-code,--build-id=none -Wl,-e,_start -o "$OUT_BIN" $BCS
  fi

  # Zero-libc verification
  NEEDED=$(llvm-readobj --needed-libs "$OUT_BIN" | awk '/NeededLibraries/,0' | tr '[:upper:]' '[:lower:]')
  if printf '%s\n' "$NEEDED" | grep -Eq '(libc\.|libstdc\+\+|libgcc|ld-linux)'; then
    rm -f "$OUT_BIN"
    echo "ERROR: build/lml links forbidden C/C++ runtime library!" >&2
    exit 1
  fi
  SIZE=$(wc -c < "$OUT_BIN" | tr -d ' ')
  echo "bootstrap: built build/lml ($SIZE bytes, zero-libc OK)"
fi
