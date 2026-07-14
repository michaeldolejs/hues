#!/bin/zsh
# Builds both app variants into ./build — no Xcode needed, Command Line Tools are enough.
#   Hues 1.0.app — "easy" build: color filters + sorting only, no Vision/OCR indexing
#   Hues 1.1.app — full build: + kind/orientation/mono filters, text/people filters, OCR search
set -e
cd "$(dirname "$0")"

build_variant() {
    local name=$1 version=$2 scratch=$3
    shift 3
    swift build -c release --scratch-path "$scratch" "$@"
    local APP="build/$name.app"
    rm -rf "$APP"
    mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
    cp "$scratch/release/Hues" "$APP/Contents/MacOS/Hues"
    cp Support/Info.plist "$APP/Contents/Info.plist"
    plutil -replace CFBundleShortVersionString -string "$version" "$APP/Contents/Info.plist"
    plutil -replace CFBundleVersion -string "$version" "$APP/Contents/Info.plist"
    cp Support/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
    codesign --force -s - "$APP"
    echo "Built: $PWD/$APP"
}

build_variant "Hues 1.1" "1.1" ".build"
build_variant "Hues 1.0" "1.0" ".build-lite" -Xswiftc -DLITE
