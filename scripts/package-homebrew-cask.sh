#!/bin/zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PROJECT_DIR/resources/Info.plist")"
if [[ -z "$APP_VERSION" ]]; then
  echo "Could not determine the app version from Info.plist." >&2
  exit 1
fi
APP_BUNDLE="$PROJECT_DIR/dist/Handy OCR.app"
ARCHIVE_PATH="$PROJECT_DIR/dist/Handy-OCR-$APP_VERSION.zip"
CASK_PATH="$PROJECT_DIR/Casks/handy-ocr.rb"

if [[ ! -d "$APP_BUNDLE" ]]; then
  "$PROJECT_DIR/scripts/build-app.sh"
fi

TEMP_ARCHIVE="$(mktemp "$PROJECT_DIR/dist/Handy-OCR-$APP_VERSION.XXXXXX.zip")"
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$TEMP_ARCHIVE"
mv -f "$TEMP_ARCHIVE" "$ARCHIVE_PATH"

CHECKSUM="$(shasum -a 256 "$ARCHIVE_PATH" | awk '{ print $1 }')"
perl -0pi -e "s/version \"[^\"]+\"/version \"$APP_VERSION\"/; s/sha256 \"[a-f0-9]+\"/sha256 \"$CHECKSUM\"/" "$CASK_PATH"

echo "Created: $ARCHIVE_PATH"
echo "Updated: $CASK_PATH"
echo "SHA-256: $CHECKSUM"
echo "Upload the archive as the v$APP_VERSION GitHub Release asset."
