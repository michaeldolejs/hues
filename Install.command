#!/bin/zsh
# Installs or updates Hues from this folder (build/ in Dropbox) into /Applications and starts it.
# Double-click it once on each Mac; after that Hues updates itself when a newer build lands here.
SRC="$(cd "$(dirname "$0")" && pwd)"

pkill -x Hues 2>/dev/null; sleep 0.5
rm -rf "/Applications/Hues.app"
ditto --norsrc --noextattr "$SRC/Hues.app" "/Applications/Hues.app"
xattr -cr "/Applications/Hues.app"                 # strip Dropbox / download attributes
codesign --force --sign - "/Applications/Hues.app" 2>/dev/null
rm -rf "/Applications/Hues 1.0.app"                # old name, superseded by Hues.app
open "/Applications/Hues.app"
echo "Hues is installed in /Applications"
