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

## Install with Homebrew (custom remote tap)

This repository is a self-contained Homebrew tap. It uses a GitHub Release
asset for the app archive and is not published to the Homebrew core repository
or a public Homebrew registry.

First create the versioned app archive:

```sh
./scripts/package-homebrew-cask.sh
```

Commit and push the changed Cask through your usual Git workflow, then upload
the generated ZIP as the `v0.1.0` GitHub Release asset:

```sh
gh release create v0.1.0 "dist/Handy-OCR-0.1.0.zip" --title "Handy OCR 0.1.0"
```

Register the remote repository as a custom tap and install Handy OCR:

```sh
brew tap YOUR_ACCOUNT/handy-ocr \
  "https://github.com/YOUR_ACCOUNT/handy-ocr.git"
brew install --cask YOUR_ACCOUNT/handy-ocr/handy-ocr
```

Replace the example GitHub URLs with your Git host's remote URL. Homebrew
downloads the ZIP from the GitHub Release and copies `Handy OCR.app` to
`/Applications`; no Homebrew central registry is involved. To remove the app
while keeping its shortcut setting, run:

```sh
brew uninstall --cask YOUR_ACCOUNT/handy-ocr/handy-ocr
```

To also remove the saved shortcut setting, run:

```sh
brew uninstall --cask --zap YOUR_ACCOUNT/handy-ocr/handy-ocr
```

The packaging script synchronizes the Cask version and SHA-256 checksum with
the release archive. Commit the changed `Casks/` files before publishing the
matching GitHub Release.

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
