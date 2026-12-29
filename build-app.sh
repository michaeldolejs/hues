#!/bin/zsh
# Builds Hues.app into ./build — no Xcode needed, Command Line Tools are enough.
# build/ syncs through Dropbox: on any Mac double-click build/Install.command once,
# after that the installed Hues updates itself whenever a newer build lands here.
# Release mode (GitHub Actions): RELEASE_VERSION=1.0 GITHUB_REPO=owner/repo ./build-app.sh
#   builds a universal Hues.app and packs dist/Hues-<version>.dmg; installs nothing.
set -e
cd "$(dirname "$0")"
BUILD=$(date +%Y%m%d%H%M%S)   # build number = timestamp, so the other Mac sees which build is newer

if [[ -n "$RELEASE_VERSION" ]]; then
    # Build and sign outside Dropbox: it adds file attributes while syncing, which breaks codesign.
    WORK=$(mktemp -d)
    trap 'rm -rf "$WORK"' EXIT
    APP="$WORK/stage/Hues.app"
    rm -rf dist && mkdir -p dist "$APP/Contents/MacOS" "$APP/Contents/Resources"
    BINS=()
    for ARCH in arm64 x86_64; do
        # -file-prefix-map keeps the builder's home folder out of the binary
        FLAGS=(-c release --scratch-path "$WORK/$ARCH" --triple $ARCH-apple-macosx14.0 -Xswiftc -file-prefix-map -Xswiftc "$PWD=.")
        swift build "${FLAGS[@]}"
        BINS+=("$(swift build "${FLAGS[@]}" --show-bin-path)/Hues")
    done
    lipo -create "${BINS[@]}" -output "$APP/Contents/MacOS/Hues"
    strip -S "$APP/Contents/MacOS/Hues"
    cp Support/Info.plist "$APP/Contents/Info.plist"
    plutil -replace CFBundleShortVersionString -string "$RELEASE_VERSION" "$APP/Contents/Info.plist"
    plutil -replace CFBundleVersion -string "$BUILD" "$APP/Contents/Info.plist"
    # A downloaded copy checks GitHub for new versions instead of Dropbox.
    plutil -insert GitHubRepo -string "${GITHUB_REPO:-michaeldolejs/hues}" "$APP/Contents/Info.plist"
    cp Support/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
    xattr -cr "$APP"
    codesign --force -s - "$APP"
    ln -s /Applications "$WORK/stage/Applications"
    hdiutil create -volname "Hues" -srcfolder "$WORK/stage" -ov -format UDZO "dist/Hues-$RELEASE_VERSION.dmg"
    echo "Done: dist/Hues-$RELEASE_VERSION.dmg"
    exit 0
fi

swift build -c release
APP="build/Hues.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Hues "$APP/Contents/MacOS/Hues"
cp Support/Info.plist "$APP/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string "1.0" "$APP/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$BUILD" "$APP/Contents/Info.plist"
cp Support/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force -s - "$APP"
echo "Built: $PWD/$APP"

cp Install.command build/ && chmod +x build/Install.command
xattr -cr build/*.app
zsh build/Install.command
