#!/usr/bin/env bash
# Build libretty_mobile_ffi.a for iOS device (aarch64-apple-ios) and Apple Silicon Simulator
# (aarch64-apple-ios-sim) and bundle them into iOS/Frameworks/RettyCore.xcframework.
set -euo pipefail

MOBILE_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RETTY_ROOT="${RETTY_ROOT:-$(cd "$MOBILE_ROOT/../Retty-desktop" && pwd)}"
FFI_DIR="$MOBILE_ROOT/rust/retty-mobile-ffi"
HEADERS_DIR="$FFI_DIR/include"
OUT_XCF="$MOBILE_ROOT/iOS/Frameworks/RettyCore.xcframework"
IOS_MIN="${IOS_MIN_VERSION:-16.0}"

# Verify libghostty-vt.a exists for both iOS targets
for dir in ios-arm64 ios-sim-arm64; do
  if [ ! -f "$RETTY_ROOT/native/$dir/libghostty-vt.a" ]; then
    echo "Missing $RETTY_ROOT/native/$dir/libghostty-vt.a — running build-libghostty-ios.sh..."
    "$MOBILE_ROOT/scripts/build-libghostty-ios.sh"
    break
  fi
done

mkdir -p "$MOBILE_ROOT/iOS/Frameworks"

echo "=== Building retty-mobile-ffi for aarch64-apple-ios (device) ==="
IPHONEOS_DEPLOYMENT_TARGET="$IOS_MIN" \
SDKROOT="$(xcrun --sdk iphoneos --show-sdk-path)" \
cargo build \
  --manifest-path "$FFI_DIR/Cargo.toml" \
  --target aarch64-apple-ios \
  --release

echo "=== Building retty-mobile-ffi for aarch64-apple-ios-sim (simulator) ==="
IPHONEOS_DEPLOYMENT_TARGET="$IOS_MIN" \
SDKROOT="$(xcrun --sdk iphonesimulator --show-sdk-path)" \
cargo build \
  --manifest-path "$FFI_DIR/Cargo.toml" \
  --target aarch64-apple-ios-sim \
  --release

DEV_LIB="$FFI_DIR/target/aarch64-apple-ios/release/libretty_mobile_ffi.a"
SIM_LIB="$FFI_DIR/target/aarch64-apple-ios-sim/release/libretty_mobile_ffi.a"

# Merge libghostty-vt.a into each staticlib with libtool so Xcode links a single self-contained archive
MERGED_DIR="$MOBILE_ROOT/.build/ios-merged"
mkdir -p "$MERGED_DIR/ios" "$MERGED_DIR/sim"

libtool -static -o "$MERGED_DIR/ios/libretty_core.a" \
  "$DEV_LIB" \
  "$RETTY_ROOT/native/ios-arm64/libghostty-vt.a"

libtool -static -o "$MERGED_DIR/sim/libretty_core.a" \
  "$SIM_LIB" \
  "$RETTY_ROOT/native/ios-sim-arm64/libghostty-vt.a"

rm -rf "$OUT_XCF"
xcodebuild -create-xcframework \
  -library "$MERGED_DIR/ios/libretty_core.a" -headers "$HEADERS_DIR" \
  -library "$MERGED_DIR/sim/libretty_core.a" -headers "$HEADERS_DIR" \
  -output "$OUT_XCF"

ls -lh "$MERGED_DIR/ios/libretty_core.a" "$MERGED_DIR/sim/libretty_core.a"
echo "Built $OUT_XCF successfully!"
