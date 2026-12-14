#!/bin/zsh
# Installs or updates Hues from this folder (build/ in Dropbox) into /Applications and starts it.
# Double-click it once on each Mac; after that Hues updates itself when a newer build lands here.
# Optional argument: which variant to open ("Hues 1.1" by default).
SRC="$(cd "$(dirname "$0")" && pwd)"
OPEN="${1:-Hues 1.1}"
cs=0; defaults read -g AppleLanguages 2>/dev/null | sed -n 2p | grep -q '"\{0,1\}cs' && cs=1

pkill -x Hues 2>/dev/null; sleep 0.5
for v in "Hues 1.1" "Hues 1.0"; do
  [[ -d "$SRC/$v.app" ]] || continue
  rm -rf "/Applications/$v.app"
  ditto --norsrc --noextattr "$SRC/$v.app" "/Applications/$v.app"
  xattr -cr "/Applications/$v.app"                 # strip Dropbox / download attributes
  codesign --force --sign - "/Applications/$v.app" 2>/dev/null
done
open "/Applications/$OPEN.app"
if (( cs )); then echo "Hues je nainstalovaný v /Applications"; else echo "Hues is installed in /Applications"; fi
