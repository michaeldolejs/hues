# Hues — requirements and plan

Running list of what I want in the app. Finished items are ticked, new ones are added at the bottom.

## Versions

Both are installed in `/Applications`; the build lands in `build/` via `zsh build-app.sh` (builds both at once).

### Hues 1.0 — "easy" version (no slow indexing)
- [x] Pick a folder on Dropbox, read-only — nothing is moved or changed
- [x] Index images + videos (preview = first frame), dominant colors, local cache outside the folder
- [x] Grid with previews + filter by color dots (Eagle-style), 20 % threshold, sorted by color share
- [x] Filter by any color — color picker + hex field, sorted by similarity (Lab/deltaE)
- [x] Sorting: Date Added, Date Modified, Size, Color (rainbow)
- [x] Quick Look with the space bar, arrow keys like in Finder (also with the preview open), double-click opens
- [x] Right click: Open, Copy, Copy Path, Rename, Move to Trash, Reveal in Finder
- [x] Cmd+Backspace moves to the trash, drag & drop out of the app
- [x] Tabs with different folders, remembered across restarts, pinch-to-zoom
- [x] Automatic detection of new files, index saved continuously
- [x] Icon in neon yellow-green (#D6F221)

### Hues 1.1 — everything from 1.0 plus
- [x] Filters: images/videos, orientation, color/black-and-white (no extra indexing)
- [x] Vision filters: Text-heavy / Little text, with people / without people (needs background OCR indexing — slow, tens of minutes for a whole library, one-off)
- [x] OCR full-text search in the toolbar (file names + text inside images)

## Backlog

- [ ] Fine-tune the color bin boundaries against a real library (once Michael has gone through the results)
- [ ] Fine-tune the Text-heavy threshold (currently >= 10 % text area, Little text < 2 %)
- [ ] Categories (Typography / UI / 3D / Pattern / Photography…) via a local CLIP model — CHECKED, FEASIBLE, postponed for now. Findings: Apple officially released MobileCLIP for CoreML, and the model (~120 MB) is already downloaded in `~/Library/Application Support/Hues/models/`. It would mean another indexing pass (about as slow as OCR) + roughly half a day of work (CLIP tokenizer in Swift, CoreML inference, UI chips). Decision: once it is clear it is worth it.

## Notes

- GitHub: git@github.com:michaeldolejs/hues.git

- Index + previews: `~/Library/Application Support/Hues/` (one index per folder)
- Color tuning: `Sources/Hues/ColorAnalyzer.swift` → `classify()`, test: `./.build/release/Hues --analyze <file>`
- Color dot threshold: `LibraryModel.filterThreshold` (0.20 = 20 % of the area)
- Color filter tolerance: `LibraryModel.customColorTolerance` (deltaE, default 25)
- "Date Added" for files bulk-synced by Dropbox on 22 May 2026 is the sync date, not the original save date — for old items Date Modified is more meaningful. New files already have the correct added date.
- Do not launch the apps from the Dropbox folder (the file provider blocks them) — hence the install into /Applications
