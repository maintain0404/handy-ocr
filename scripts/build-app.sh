#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT_DIR/dist/Handy OCR.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

cd "$ROOT_DIR"
cargo build --release

HELPER_PATH="$(find "$ROOT_DIR/target/release/build" -path '*/out/handy-ocr-helper' -type f -print0 \
  | xargs -0 ls -t \
  | head -1)"
if [[ -z "$HELPER_PATH" ]]; then
  echo "Could not locate handy-ocr-helper." >&2
  exit 1
fi

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$ROOT_DIR/target/release/handy-ocr" "$MACOS_DIR/handy-ocr"
cp "$HELPER_PATH" "$RESOURCES_DIR/handy-ocr-helper"
cp "$ROOT_DIR/resources/Info.plist" "$CONTENTS_DIR/Info.plist"

codesign --force --deep --sign - "$APP_DIR"
echo "$APP_DIR"
