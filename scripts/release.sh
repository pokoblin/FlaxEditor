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
xcodebuild -project "$APP_NAME.xcodeproj" -scheme "$APP_NAME" -configuration Release -destination "generic/platform=macOS" SYMROOT="$PWD/build" COMPILER_INDEX_STORE_ENABLE=NO \
    CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO OTHER_CODE_SIGN_FLAGS="--timestamp" build -quiet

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
    # notarytool exits 0 even when the submission is Invalid, so check the status itself
    RESULT=$(xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait 2>&1 | tee /dev/stderr)
    if ! grep -q "status: Accepted" <<< "$RESULT"; then
        ID=$(grep -m1 -oE "id: [0-9a-f-]{36}" <<< "$RESULT" | cut -d' ' -f2)
        xcrun notarytool log "$ID" --keychain-profile "$PROFILE" >&2
        exit 1
    fi
    xcrun stapler staple "$DMG"
    xcrun stapler validate "$DMG"
    spctl -a -t open --context context:primary-signature -vv "$DMG"
fi

shasum -a 256 "$DMG"
echo "$DMG"
