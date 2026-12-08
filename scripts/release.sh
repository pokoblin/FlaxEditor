#!/bin/zsh
# Build a Developer ID signed Release, package it as a DMG, and notarize + staple it.
# Usage: scripts/release.sh [--skip-notarize]
# Notarization reads credentials from a keychain profile (default name: flaxeditor-notary), created once with:
#   xcrun notarytool store-credentials flaxeditor-notary --apple-id <id> --team-id VS555M5VA8 --password <app-specific password>
set -euo pipefail

cd "$(dirname "$0")/.."
APP_NAME=FlaxEditor
PROFILE="${NOTARY_PROFILE:-flaxeditor-notary}"
OUT=build/dist
BUILT="build/Release/$APP_NAME.app"

rm -rf "build/Release"
xcodebuild -project "$APP_NAME.xcodeproj" -scheme "$APP_NAME" -configuration Release -destination "generic/platform=macOS" SYMROOT="$PWD/build" COMPILER_INDEX_STORE_ENABLE=NO build -quiet

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$BUILT/Contents/Info.plist")
DMG="$OUT/$APP_NAME-$VERSION.dmg"

codesign --verify --deep --strict --verbose=2 "$BUILT"

rm -rf "$OUT" && mkdir -p "$OUT/stage"
ditto "$BUILT" "$OUT/stage/$APP_NAME.app"
ln -s /Applications "$OUT/stage/Applications"
hdiutil create -volname "$APP_NAME $VERSION" -srcfolder "$OUT/stage" -fs HFS+ -format UDZO -ov "$DMG" -quiet
rm -rf "$OUT/stage"
codesign --sign "Developer ID Application" --timestamp "$DMG"

if [[ "${1:-}" != "--skip-notarize" ]]; then
    xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait
    xcrun stapler staple "$DMG"
    xcrun stapler validate "$DMG"
    spctl -a -t open --context context:primary-signature -vv "$DMG"
fi

shasum -a 256 "$DMG"
echo "$DMG"
