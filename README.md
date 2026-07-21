# Handy OCR

[Korean](README-kr.md)

Handy OCR is a macOS menu bar app that starts a region capture with a global
shortcut, recognizes Korean and English text with Apple Vision, and copies the
result to the clipboard.

## Features

- Default global shortcut: `⌘⇧2`
- Native macOS region-selection interface
- On-device Korean and English OCR powered by Apple Vision
- Success and failure dialogs after OCR
- Customizable shortcut from the menu bar `Settings…` item
- Persistent shortcut configuration at
  `~/Library/Application Support/HandyOCR/shortcut.txt`

## Requirements

- macOS 13 or later
- Apple Silicon or Intel Mac
- Rust toolchain
- Xcode or Xcode Command Line Tools

## Build

Development build:

```sh
cargo build
```

Build the executable app bundle:

```sh
chmod +x scripts/build-app.sh
./scripts/build-app.sh
```

The finished app is created at `dist/Handy OCR.app`.

## Usage

1. Launch `Handy OCR.app`.
2. Allow screen recording access if macOS requests it.
3. Press `⌘⇧2`, then drag over the region you want to recognize.
4. After successful OCR, the recognized text is copied to the clipboard and a
   result dialog appears.
5. To change the shortcut, choose `Settings…` from the Handy OCR menu bar icon.

To update screen recording access later, open **System Settings → Privacy &
Security → Screen & System Audio Recording** and enable Handy OCR.

## Test

```sh
cargo test
```
