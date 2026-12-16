#!/usr/bin/env bash
# Cross-compile libghostty-vt.a for Android (arm64-v8a and x86_64) at the pinned Ghostty commit.
# Uses Android NDK Bionic sysroot via ZIG_LIBC and preserves 16 KB page alignment.
set -euo pipefail

MOBILE_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RETTY_ROOT="${RETTY_ROOT:-$(cd "$MOBILE_ROOT/../Retty-desktop" && pwd)}"
COMMIT="$(tr -d '[:space:]' < "$RETTY_ROOT/native/GHOSTTY_COMMIT")"
WORK="${WORK:-$MOBILE_ROOT/.build/libghostty-android}"
ZIG_VERSION="${ZIG_VERSION:-0.17.0}"
API_LEVEL="${ANDROID_API_LEVEL:-26}"
ABIS="${ANDROID_ABIS:-arm64-v8a x86_64}"

# 1. Locate Android NDK (prefer r27+ for 16KB page alignment)
if [ -z "${ANDROID_NDK_HOME:-}" ]; then
  SDK_ROOT="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
  for cand in $(ls -1d "$SDK_ROOT/ndk/"* 2>/dev/null | sort -Vr); do
    if [ -d "$cand/toolchains/llvm/prebuilt" ]; then
      ANDROID_NDK_HOME="$cand"
      break
    fi
  done
fi
if [ -z "${ANDROID_NDK_HOME:-}" ] || [ ! -d "$ANDROID_NDK_HOME" ]; then
  echo "ERROR: Android NDK not found. Set ANDROID_NDK_HOME." >&2
  exit 1
fi
PREBUILT="$(ls -1d "$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/"* | head -n 1)"
SYSROOT="$PREBUILT/sysroot"
echo "Using Android NDK: $ANDROID_NDK_HOME (API $API_LEVEL)"

# 2. Locate or download exact Zig version into .tools/
ZIG_BIN="${ZIG_BIN:-}"
if [ -z "$ZIG_BIN" ]; then
  if command -v zig >/dev/null 2>&1 && zig version | grep -q "^${ZIG_VERSION}"; then
    ZIG_BIN="$(command -v zig)"
  else
    HOST_ARCH="$(uname -m)"
    HOST_OS="$(uname -s)"
    case "${HOST_OS}-${HOST_ARCH}" in
      Darwin-arm64) ZIG_SLUG="zig-aarch64-macos-${ZIG_VERSION}" ;;
      Darwin-x86_64) ZIG_SLUG="zig-x86_64-macos-${ZIG_VERSION}" ;;
      Linux-x86_64) ZIG_SLUG="zig-x86_64-linux-${ZIG_VERSION}" ;;
      Linux-aarch64) ZIG_SLUG="zig-aarch64-linux-${ZIG_VERSION}" ;;
      *) echo "Unsupported host: ${HOST_OS}-${HOST_ARCH}" >&2; exit 1 ;;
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

# 3. Checkout Ghostty at pinned commit
mkdir -p "$WORK"
if [ ! -d "$WORK/ghostty/.git" ]; then
  git clone --filter=blob:none --no-checkout -q https://github.com/ghostty-org/ghostty.git "$WORK/ghostty"
fi
git -C "$WORK/ghostty" fetch -q origin "$COMMIT" 2>/dev/null || true
git -C "$WORK/ghostty" checkout -q "$COMMIT"

# 4. Build libghostty-vt.a per Android ABI
for ABI in $ABIS; do
  case "$ABI" in
    arm64-v8a)
      ZIG_TARGET="aarch64-linux-android"
      NDK_TRIPLE="aarch64-linux-android"
      ;;
    x86_64)
      ZIG_TARGET="x86_64-linux-android"
      NDK_TRIPLE="x86_64-linux-android"
      ;;
    *)
      echo "Unsupported Android ABI: $ABI" >&2
      exit 1
      ;;
  esac

  OUT_PREFIX="$WORK/out-$ABI"
  OUT_DIR="$RETTY_ROOT/native/android-$ABI"
  mkdir -p "$OUT_DIR"
  rm -rf "$OUT_PREFIX"

  echo "=== Building libghostty-vt for Android $ABI (${ZIG_TARGET}.${API_LEVEL}) ==="
  (
    cd "$WORK/ghostty"
    ANDROID_NDK_HOME="$ANDROID_NDK_HOME" \
    "$ZIG_BIN" build \
      -Demit-lib-vt=true \
      -Demit-xcframework=false \
      -Dtarget="${ZIG_TARGET}.${API_LEVEL}" \
      -Doptimize=ReleaseFast \
      --prefix "$OUT_PREFIX"
  )

  cp "$OUT_PREFIX/lib/libghostty-vt.a" "$OUT_DIR/libghostty-vt.a"
  ls -lh "$OUT_DIR/libghostty-vt.a"
done

echo "Done! Android libghostty-vt.a artifacts are ready under $RETTY_ROOT/native/android-*"
