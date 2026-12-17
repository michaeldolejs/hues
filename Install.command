#!/bin/zsh
# Installs or updates Hues from this folder (build/ in Dropbox) into /Applications and starts it.
# Double-click it once on each Mac; after that Hues updates itself when a newer build lands here.
# Optional argument: which variant to open ("Hues 1.1" by default).
SRC="$(cd "$(dirname "$0")" && pwd)"
OPEN="${1:-Hues 1.1}"

pkill -x Hues 2>/dev/null; sleep 0.5
for v in "Hues 1.1" "Hues 1.0"; do
  [[ -d "$SRC/$v.app" ]] || continue
  rm -rf "/Applications/$v.app"
  ditto --norsrc --noextattr "$SRC/$v.app" "/Applications/$v.app"
  xattr -cr "/Applications/$v.app"                 # strip Dropbox / download attributes
  codesign --force --sign - "/Applications/$v.app" 2>/dev/null
done
open "/Applications/$OPEN.app"
echo "Hues is installed in /Applications"
