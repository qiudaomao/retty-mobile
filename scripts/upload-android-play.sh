#!/usr/bin/env bash
# Build and upload Retty for Android to Google Play Console (play flavor .aab)
# or build a signed direct-download GitHub Release APK (github flavor .apk).
#
# Usage:
#   scripts/upload-android-play.sh --init-keystore             # Generate ~/.android/retty-upload.jks & android/keystore.properties
#   scripts/upload-android-play.sh --bundle-only               # Build signed playRelease .aab (for Google Play Console)
#   scripts/upload-android-play.sh --track internal            # Build & upload playRelease .aab via fastlane supply
#   scripts/upload-android-play.sh --github-apk                # Build signed githubRelease .apk + SHA256SUMS.txt
#   scripts/upload-android-play.sh --build-rust --bundle-only  # Rebuild libretty_mobile_ffi.so first
#
# Environment variables (optional):
#   PLAY_JSON_KEY   Path to Google Play Console Service Account JSON key (for CLI upload)
#   PLAY_TRACK      Track: internal (default), alpha, beta, or production
#   KEYSTORE_PATH   Override path for --init-keystore (default: ~/.android/retty-upload.jks)
set -euo pipefail

MOBILE_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ANDROID_DIR="$MOBILE_ROOT/android"
KEYSTORE_PROPS="$ANDROID_DIR/keystore.properties"
DEFAULT_KEYSTORE="${KEYSTORE_PATH:-$HOME/.android/retty-upload.jks}"
PACKAGE_NAME="com.retty.mobile"

DO_INIT_KEYSTORE=0
DO_BUILD_RUST=0
DO_BUNDLE_PLAY=1
DO_UPLOAD_PLAY=1
DO_GITHUB_APK=0
PLAY_TRACK="${PLAY_TRACK:-internal}"

while [ $# -gt 0 ]; do
  case "$1" in
    --init-keystore) DO_INIT_KEYSTORE=1; DO_BUNDLE_PLAY=0; DO_UPLOAD_PLAY=0 ;;
    --build-rust)    DO_BUILD_RUST=1 ;;
    --bundle-only)   DO_BUNDLE_PLAY=1; DO_UPLOAD_PLAY=0 ;;
    --github-apk)    DO_GITHUB_APK=1; DO_BUNDLE_PLAY=0; DO_UPLOAD_PLAY=0 ;;
    --track)         shift; PLAY_TRACK="${1:?missing track name}" ;;
    -h|--help)
      sed -n '2,15p' "$0"
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 1
      ;;
  esac
  shift
done

if [ "$DO_INIT_KEYSTORE" -eq 1 ]; then
  if [ -f "$DEFAULT_KEYSTORE" ]; then
    echo "Keystore already exists at $DEFAULT_KEYSTORE"
    echo "Refusing to overwrite an existing upload key (losing it blocks Play Store updates!)."
    exit 1
  fi
  mkdir -p "$(dirname "$DEFAULT_KEYSTORE")"
  PASS="$(openssl rand -base64 24 | tr -dc 'A-Za-z0-9' | head -c 24)"
  ALIAS="retty-upload"
  keytool -genkeypair -v \
    -keystore "$DEFAULT_KEYSTORE" \
    -storetype PKCS12 \
    -keyalg RSA \
    -keysize 4096 \
    -validity 10000 \
    -alias "$ALIAS" \
    -storepass "$PASS" \
    -keypass "$PASS" \
    -dname "CN=Retty, OU=Mobile, O=Retty, L=Unknown, ST=Unknown, C=US"

  cat > "$KEYSTORE_PROPS" <<EOF
storeFile=$DEFAULT_KEYSTORE
storePassword=$PASS
keyAlias=$ALIAS
keyPassword=$PASS
EOF
  chmod 600 "$DEFAULT_KEYSTORE" "$KEYSTORE_PROPS"
  echo ""
  echo "=== Created Android upload keystore ==="
  echo "Keystore:   $DEFAULT_KEYSTORE"
  echo "Properties: $KEYSTORE_PROPS (gitignored)"
  echo "IMPORTANT:  Back up $DEFAULT_KEYSTORE and $KEYSTORE_PROPS securely (e.g. password manager)."
  exit 0
fi

if [ ! -f "$KEYSTORE_PROPS" ] && [ -z "${RETTY_KEYSTORE_PATH:-}" ]; then
  echo "No release keystore configured ($KEYSTORE_PROPS not found)." >&2
  echo "Run: scripts/upload-android-play.sh --init-keystore" >&2
  exit 1
fi

if [ "$DO_BUILD_RUST" -eq 1 ] || [ ! -f "$ANDROID_DIR/app/src/main/jniLibs/arm64-v8a/libretty_mobile_ffi.so" ]; then
  echo "=== Building Android Rust JNI libraries ==="
  PATH="$HOME/.cargo/bin:$PATH" RUSTUP_TOOLCHAIN="${RUSTUP_TOOLCHAIN:-nightly-2026-11-03}" \
    "$MOBILE_ROOT/scripts/build-android-jni.sh"
fi

if [ "$DO_GITHUB_APK" -eq 1 ]; then
  echo "=== Building signed GitHub Release APK (githubRelease) ==="
  (cd "$ANDROID_DIR" && ./gradlew assembleGithubRelease)
  APK_SRC="$ANDROID_DIR/app/build/outputs/apk/github/release/app-github-release.apk"
  OUT_DIR="$MOBILE_ROOT/.build/android-release"
  mkdir -p "$OUT_DIR"
  VER=$(grep -m1 'versionName' "$ANDROID_DIR/app/build.gradle.kts" | sed -E 's/.*"([^"]+)".*/\1/')
  APK_OUT="$OUT_DIR/Retty-android-v${VER}-arm64-v8a.apk"
  cp "$APK_SRC" "$APK_OUT"
  (cd "$OUT_DIR" && shasum -a 256 "$(basename "$APK_OUT")" > SHA256SUMS.txt)
  echo ""
  echo "=== GitHub Release APK ready ==="
  echo "APK:      $APK_OUT"
  echo "Checksum: $OUT_DIR/SHA256SUMS.txt"
  cat "$OUT_DIR/SHA256SUMS.txt"
  exit 0
fi

if [ "$DO_BUNDLE_PLAY" -eq 1 ]; then
  echo "=== Building signed Google Play App Bundle (playRelease) ==="
  (cd "$ANDROID_DIR" && ./gradlew bundlePlayRelease)
  AAB_PATH="$ANDROID_DIR/app/build/outputs/bundle/playRelease/app-play-release.aab"

  # Safety check: verify REQUEST_INSTALL_PACKAGES is NOT present in Play merged manifest
  MERGED_MANIFEST="$ANDROID_DIR/app/build/intermediates/merged_manifest/playRelease/processPlayReleaseMainManifest/AndroidManifest.xml"
  if [ -f "$MERGED_MANIFEST" ] && grep -q "REQUEST_INSTALL_PACKAGES" "$MERGED_MANIFEST"; then
    echo "ERROR: REQUEST_INSTALL_PACKAGES leaked into playRelease manifest!" >&2
    exit 1
  fi

  echo ""
  echo "=== Google Play App Bundle ready ==="
  echo "AAB:     $AAB_PATH"
  echo "Size:    $(du -h "$AAB_PATH" | awk '{print $1}')"
  echo "Package: $PACKAGE_NAME"
  echo "Policy:  Self-update disabled & REQUEST_INSTALL_PACKAGES stripped ✓"
fi

if [ "$DO_UPLOAD_PLAY" -eq 1 ]; then
  AAB_PATH="$ANDROID_DIR/app/build/outputs/bundle/playRelease/app-play-release.aab"
  if [ -z "${PLAY_JSON_KEY:-}" ]; then
    echo ""
    echo "PLAY_JSON_KEY is not set — skipping CLI upload."
    echo "For your FIRST upload, drag-and-drop this .aab into Google Play Console:"
    echo "  $AAB_PATH"
    echo "For automated CLI uploads later, export PLAY_JSON_KEY=/path/to/play-service-account.json and re-run."
    exit 0
  fi
  if ! command -v fastlane >/dev/null 2>&1; then
    echo "fastlane not found. Install via: brew install fastlane" >&2
    exit 1
  fi
  echo ""
  echo "=== Uploading to Google Play Console (track: $PLAY_TRACK) ==="
  fastlane supply \
    --package_name "$PACKAGE_NAME" \
    --aab "$AAB_PATH" \
    --track "$PLAY_TRACK" \
    --json_key "$PLAY_JSON_KEY" \
    --skip_upload_metadata true \
    --skip_upload_images true \
    --skip_upload_screenshots true
fi
