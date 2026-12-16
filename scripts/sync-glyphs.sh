#!/usr/bin/env bash
# Sync Retty's curated agent/toolchain glyph PNGs into both Android and iOS assets.
set -euo pipefail

MOBILE_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RETTY_ROOT="${RETTY_ROOT:-$(cd "$MOBILE_ROOT/../Retty-desktop" && pwd)}"
SRC_GLYPHS="$RETTY_ROOT/assets/glyphs"
DST_ANDROID="$MOBILE_ROOT/android/app/src/main/assets/glyphs"
DST_IOS="$MOBILE_ROOT/iOS/Retty/Resources/Glyphs"

mkdir -p "$DST_ANDROID" "$DST_IOS"
cp "$SRC_GLYPHS"/*.png "$DST_ANDROID/"
cp "$SRC_GLYPHS"/*.png "$DST_IOS/"
echo "Synced $(ls -1 "$DST_IOS"/*.png | wc -l | tr -d ' ') glyph PNGs to Android & iOS"
