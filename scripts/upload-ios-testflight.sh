#!/usr/bin/env bash
# Archive Retty for iOS and upload it to App Store Connect / TestFlight.
#
# Usage:
#   scripts/upload-ios-testflight.sh                  # Archive + upload to TestFlight
#   scripts/upload-ios-testflight.sh --archive-only   # Build Release .xcarchive only
#   scripts/upload-ios-testflight.sh --upload-only    # Upload existing .xcarchive
#   scripts/upload-ios-testflight.sh --open-organizer # Open existing .xcarchive in Xcode Organizer
#   scripts/upload-ios-testflight.sh --build-rust     # Rebuild RettyCore.xcframework first
set -euo pipefail

MOBILE_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IOS_DIR="$MOBILE_ROOT/iOS"
PROJECT="$IOS_DIR/Retty.xcodeproj"
SCHEME="Retty"
TEAM_ID="${TEAM_ID:-SGZE33W2XX}"
ARCHIVE_DIR="$MOBILE_ROOT/.build/ios-archive"
ARCHIVE_PATH="$ARCHIVE_DIR/Retty.xcarchive"
EXPORT_DIR="$ARCHIVE_DIR/export"
EXPORT_OPTIONS="$ARCHIVE_DIR/ExportOptions.plist"

DO_BUILD_RUST=0
DO_ARCHIVE=1
DO_UPLOAD=1
OPEN_ORGANIZER=0

for arg in "$@"; do
  case "$arg" in
    --build-rust)     DO_BUILD_RUST=1 ;;
    --archive-only)   DO_UPLOAD=0 ;;
    --upload-only)    DO_ARCHIVE=0 ;;
    --open-organizer) DO_ARCHIVE=0; DO_UPLOAD=0; OPEN_ORGANIZER=1 ;;
    -h|--help)
      sed -n '2,10p' "$0"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

mkdir -p "$ARCHIVE_DIR"

if [ "$DO_BUILD_RUST" -eq 1 ] || [ ! -d "$IOS_DIR/Frameworks/RettyCore.xcframework" ]; then
  echo "=== Building RettyCore.xcframework ==="
  "$MOBILE_ROOT/scripts/build-ios-xcframework.sh"
fi

if [ "$DO_ARCHIVE" -eq 1 ]; then
  echo "=== Archiving $SCHEME (Release, generic/platform=iOS) ==="
  rm -rf "$ARCHIVE_PATH"
  xcodebuild \
    -project "$PROJECT" \
    -scheme "$SCHEME" \
    -configuration Release \
    -destination "generic/platform=iOS" \
    -archivePath "$ARCHIVE_PATH" \
    -allowProvisioningUpdates \
    archive

  APP_PLIST="$ARCHIVE_PATH/Products/Applications/Retty.app/Info.plist"
  echo ""
  echo "=== Archive summary ==="
  echo "Path:    $ARCHIVE_PATH"
  echo "Bundle:  $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP_PLIST")"
  echo "Version: $(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_PLIST") ($(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP_PLIST"))"
fi

if [ "$OPEN_ORGANIZER" -eq 1 ]; then
  if [ ! -d "$ARCHIVE_PATH" ]; then
    echo "Archive not found at $ARCHIVE_PATH — run with --archive-only first." >&2
    exit 1
  fi
  open "$ARCHIVE_PATH"
  exit 0
fi

if [ "$DO_UPLOAD" -eq 1 ]; then
  if [ ! -d "$ARCHIVE_PATH" ]; then
    echo "Archive not found at $ARCHIVE_PATH — run without --upload-only first." >&2
    exit 1
  fi

  cat > "$EXPORT_OPTIONS" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>destination</key>
	<string>upload</string>
	<key>method</key>
	<string>app-store-connect</string>
	<key>signingStyle</key>
	<string>automatic</string>
	<key>teamID</key>
	<string>${TEAM_ID}</string>
	<key>uploadSymbols</key>
	<true/>
	<key>manageAppVersionAndBuildNumber</key>
	<false/>
</dict>
</plist>
EOF

  rm -rf "$EXPORT_DIR"
  echo ""
  echo "=== Uploading archive to App Store Connect / TestFlight ==="
  xcodebuild \
    -exportArchive \
    -archivePath "$ARCHIVE_PATH" \
    -exportPath "$EXPORT_DIR" \
    -exportOptionsPlist "$EXPORT_OPTIONS" \
    -allowProvisioningUpdates
fi
