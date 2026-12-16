#!/usr/bin/env bash
# Build libretty_mobile_ffi.so (with statically linked libghostty-vt.a + russh) for Android ABIs
# with 16 KB ELF page alignment and copy into android/app/src/main/jniLibs/.
set -euo pipefail

MOBILE_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RETTY_ROOT="${RETTY_ROOT:-$(cd "$MOBILE_ROOT/../Retty-desktop" && pwd)}"
FFI_DIR="$MOBILE_ROOT/rust/retty-mobile-ffi"
JNI_OUT="$MOBILE_ROOT/android/app/src/main/jniLibs"
API_LEVEL="${ANDROID_API_LEVEL:-26}"
PROFILE="${CARGO_PROFILE:-release}"

if [ -z "${ANDROID_NDK_HOME:-}" ]; then
  SDK_ROOT="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
  for cand in $(ls -1d "$SDK_ROOT/ndk/"* 2>/dev/null | sort -Vr); do
    if [ -d "$cand/toolchains/llvm/prebuilt" ]; then
      ANDROID_NDK_HOME="$cand"
      break
    fi
  done
fi
export ANDROID_NDK_HOME

# Default to arm64-v8a; include x86_64 if rustup target is installed
TARGETS=()
if [ -f "$RETTY_ROOT/native/android-arm64-v8a/libghostty-vt.a" ]; then
  TARGETS+=("-t" "arm64-v8a")
fi
if [ -f "$RETTY_ROOT/native/android-x86_64/libghostty-vt.a" ] && rustup target list --installed | grep -q "^x86_64-linux-android$"; then
  TARGETS+=("-t" "x86_64")
fi

if [ "${#TARGETS[@]}" -eq 0 ]; then
  echo "ERROR: No Android libghostty-vt.a found. Run scripts/build-libghostty-android.sh first." >&2
  exit 1
fi

mkdir -p "$JNI_OUT"
EXTRA_FLAGS=()
if [ "$PROFILE" = "release" ]; then
  EXTRA_FLAGS+=("--release")
fi

# Enforce 16 KB ELF page alignment for Android 15+ / Google Play compliance
export RUSTFLAGS="${RUSTFLAGS:-} -C link-arg=-Wl,-z,max-page-size=16384"

echo "Building libretty_mobile_ffi.so with cargo-ndk (NDK: $ANDROID_NDK_HOME, API $API_LEVEL)..."
(
  cd "$FFI_DIR"
  cargo ndk \
    "${TARGETS[@]}" \
    -P "$API_LEVEL" \
    -o "$JNI_OUT" \
    build "${EXTRA_FLAGS[@]}"
)

ls -lh "$JNI_OUT"/*/*.so
