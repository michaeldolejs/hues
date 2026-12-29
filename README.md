![Hues](docs/preview.png)

# Hues

A small Mac app for browsing an inspiration folder by colour, like the colour filter in Eagle, but on top of the folder you already have (for example in Dropbox). Browsing never moves or changes your files; Rename and Move to Trash happen only when you choose them.

## Download

**[Download the latest Hues (DMG)](https://github.com/michaeldolejs/hues/releases/latest)**, open it and drag Hues into Applications. Requires macOS 14 or later, Apple Silicon or Intel.

Hues isn't signed with an Apple Developer ID, so macOS blocks the first launch. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.

When a new version comes out, Hues tells you and offers the download. Everything runs on your Mac: your images are never uploaded anywhere.

## How it works

- On first launch you pick a folder (for example a Dropbox `Inspiration` folder).
- In the background the app goes through the images and videos, works out their dominant colours and keeps an index and thumbnails in `~/Library/Application Support/Hues/`. It never writes into your folder.
- Colour dots at the top filter the grid by colour.
- Next to them, a colour picker and hex field filter by any colour, sorted by similarity (Lab / deltaE).
- Sorting in the toolbar: date added, date modified, size, colour (rainbow), aspect ratio, format.
- Click selects, arrow keys move around the grid like in Finder, Space opens Quick Look (arrows keep working while it's open), double-click opens, right-click shows more actions.
- New files in the folder are picked up automatically (FSEvents), or with the refresh button.
- The index is saved as it goes, so you can quit the app at any time without losing work.
- The UI is in English.

## Build

Apple's Command Line Tools are enough (no Xcode):

```
zsh build-app.sh
```

This builds `build/Hues 1.1.app` and `build/Hues 1.0.app` and installs both into `/Applications`. On another Mac, double-click `build/Install.command` once; after that Hues updates itself whenever a newer build appears in Dropbox.

## Tuning the colours

The classifier lives in `Sources/Hues/ColorAnalyzer.swift` (the `classify` function, HSV thresholds).
To test a specific file:

```
./.build/release/Hues --analyze path/to/image.png
```

It prints the dominant hex and the share of each colour bin.

## Formats

Images: JPG, PNG, GIF, WebP, HEIC, TIFF, BMP, AVIF · Videos: MP4, MOV, M4V, WebM (thumbnail = first frame via Quick Look). Dropbox online-only files are fetched automatically while indexing.

## Contact

Questions or problems: [michael.dolejs@me.com](mailto:michael.dolejs@me.com)
