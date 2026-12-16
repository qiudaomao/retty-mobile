#!/usr/bin/env bash
# Cross-compile libghostty-vt.a for iOS device (aarch64-ios) and Apple Silicon Simulator (aarch64-ios-simulator)
# at the pinned Ghostty commit (`../Retty/native/GHOSTTY_COMMIT`).
set -euo pipefail

MOBILE_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RETTY_ROOT="${RETTY_ROOT:-$(cd "$MOBILE_ROOT/../Retty-desktop" && pwd)}"
COMMIT="$(tr -d '[:space:]' < "$RETTY_ROOT/native/GHOSTTY_COMMIT")"
WORK="${WORK:-$MOBILE_ROOT/.build/libghostty-ios}"
ZIG_VERSION="${ZIG_VERSION:-0.17.0}"
IOS_MIN="${IOS_MIN_VERSION:-16.0}"
TARGETS="${IOS_TARGETS:-ios-arm64 ios-sim-arm64}"

# 1. Locate cached Zig or download exact version into .tools/
ZIG_BIN="${ZIG_BIN:-}"
if [ -z "$ZIG_BIN" ]; then
  if command -v zig >/dev/null 2>&1 && zig version | grep -q "^${ZIG_VERSION}"; then
    ZIG_BIN="$(command -v zig)"
  else
    HOST_ARCH="$(uname -m)"
    case "$HOST_ARCH" in
      arm64) ZIG_SLUG="zig-aarch64-macos-${ZIG_VERSION}" ;;
      x86_64) ZIG_SLUG="zig-x86_64-macos-${ZIG_VERSION}" ;;
      *) echo "Unsupported host arch: $HOST_ARCH" >&2; exit 1 ;;
    esac
    TOOL_DIR="$MOBILE_ROOT/.tools/$ZIG_SLUG"
    if [ ! -x "$TOOL_DIR/zig" ]; then
      mkdir -p "$MOBILE_ROOT/.tools"
      TARBALL="$MOBILE_ROOT/.tools/${ZIG_SLUG}.tar.xz"
      echo "Downloading Zig ${ZIG_VERSION} (${ZIG_SLUG})..."
      curl -fL "https://ziglang.org/download/${ZIG_VERSION}/${ZIG_SLUG}.tar.xz" -o "$TARBALL"
      tar -xf "$TARBALL" -C "$MOBILE_ROOT/.tools"
      rm -f "$TARBALL"
    fi
    ZIG_BIN="$TOOL_DIR/zig"
  fi
fi
echo "Using Zig: $ZIG_BIN ($("$ZIG_BIN" version))"

# 2. Reuse existing Ghostty checkout if available, otherwise clone
GHOSTTY_DIR="$MOBILE_ROOT/.build/libghostty-android/ghostty"
if [ ! -d "$GHOSTTY_DIR/.git" ]; then
  mkdir -p "$WORK"
  GHOSTTY_DIR="$WORK/ghostty"
  if [ ! -d "$GHOSTTY_DIR/.git" ]; then
    git clone --filter=blob:none --no-checkout -q https://github.com/ghostty-org/ghostty.git "$GHOSTTY_DIR"
  fi
fi
git -C "$GHOSTTY_DIR" fetch -q origin "$COMMIT" 2>/dev/null || true
git -C "$GHOSTTY_DIR" checkout -q "$COMMIT"

mkdir -p "$WORK"

# 3. Build libghostty-vt.a per iOS target
for TGT in $TARGETS; do
  case "$TGT" in
    ios-arm64)
      ZIG_TARGET="aarch64-ios.${IOS_MIN}"
      ;;
    ios-sim-arm64)
      ZIG_TARGET="aarch64-ios.${IOS_MIN}-simulator"
      ;;
    ios-sim-x86_64)
      ZIG_TARGET="x86_64-ios.${IOS_MIN}-simulator"
      ;;
    *)
      echo "Unsupported iOS target: $TGT" >&2
      exit 1
      ;;
  esac

  OUT_PREFIX="$WORK/out-$TGT"
  OUT_DIR="$RETTY_ROOT/native/$TGT"
  mkdir -p "$OUT_DIR"
  rm -rf "$OUT_PREFIX"

  echo "=== Building libghostty-vt for $TGT (${ZIG_TARGET}) ==="
  (
    cd "$GHOSTTY_DIR"
    "$ZIG_BIN" build \
      -Demit-lib-vt=true \
      -Demit-xcframework=false \
      -Dtarget="${ZIG_TARGET}" \
      -Doptimize=ReleaseFast \
      --prefix "$OUT_PREFIX"
  )

  cp "$OUT_PREFIX/lib/libghostty-vt.a" "$OUT_DIR/libghostty-vt.a"
  ls -lh "$OUT_DIR/libghostty-vt.a"
done

echo "Done! iOS libghostty-vt.a artifacts are ready under $RETTY_ROOT/native/ios-*"
