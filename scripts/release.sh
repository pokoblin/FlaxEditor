#!/bin/zsh
# Build a Developer ID signed Release, package it as a DMG, notarize + staple it, and write the Sparkle appcast.
# Usage: scripts/release.sh [--skip-notarize] [--publish]
#   --skip-notarize  local check only: no notarization, no build number check against the latest Release
#   --publish        after everything passed, create the GitHub Release vX.Y.Z with the DMG and appcast.xml
# Notarization reads credentials from a keychain profile (default name: flaxeditor-notary), created once with:
#   xcrun notarytool store-credentials flaxeditor-notary --apple-id <id> --team-id VS555M5VA8 --password <app-specific password>
# The appcast is signed with the EdDSA key in the login keychain (Sparkle generate_keys; back it up with generate_keys -x).
set -euo pipefail

cd "$(dirname "$0")/.."
APP_NAME=FlaxEditor
REPO=pokoblin/FlaxEditor
PROFILE="${NOTARY_PROFILE:-flaxeditor-notary}"
IDENTITY="Developer ID Application"
OUT=build/dist
BUILT="build/Release/$APP_NAME.app"
PBXPROJ="$APP_NAME.xcodeproj/project.pbxproj"

SKIP_NOTARIZE=0
PUBLISH=0
for arg in "$@"; do
    case "$arg" in
        --skip-notarize) SKIP_NOTARIZE=1 ;;
        --publish) PUBLISH=1 ;;
        *) echo "unknown option: $arg" >&2; exit 2 ;;
    esac
done
if (( SKIP_NOTARIZE && PUBLISH )); then echo "--publish needs a notarized build" >&2; exit 2; fi

build_number() { grep -m1 -oE 'CURRENT_PROJECT_VERSION = [0-9]+' | grep -oE '[0-9]+$'; }

# 1. Sparkle compares CFBundleVersion: every release needs a larger build number than the latest Release
BUILD=$(build_number < "$PBXPROJ")
if (( ! SKIP_NOTARIZE )); then
    LATEST_TAG=$(gh release view -R "$REPO" --json tagName -q .tagName)
    git fetch -q origin "refs/tags/${LATEST_TAG}:refs/tags/${LATEST_TAG}"
    LATEST_BUILD=$(git show "${LATEST_TAG}:${PBXPROJ}" | build_number)
    if (( BUILD <= LATEST_BUILD )); then
        echo "CURRENT_PROJECT_VERSION ($BUILD) must be larger than $LATEST_BUILD of the latest Release $LATEST_TAG" >&2
        exit 1
    fi
fi

# Sparkle's command line tools come with its SPM package
xcodebuild -resolvePackageDependencies -project "$APP_NAME.xcodeproj" -scheme "$APP_NAME" -quiet
DERIVED=$(xcodebuild -project "$APP_NAME.xcodeproj" -scheme "$APP_NAME" -showBuildSettings 2>/dev/null | awk -F' = ' '/ BUILD_DIR = /{print $2; exit}')
SPARKLE_BIN="${DERIVED%/Build/Products}/SourcePackages/artifacts/sparkle/Sparkle/bin"
[[ -x "$SPARKLE_BIN/generate_appcast" ]] || { echo "Sparkle tools not found in $SPARKLE_BIN" >&2; exit 1; }

rm -rf "build/Release"
xcodebuild -project "$APP_NAME.xcodeproj" -scheme "$APP_NAME" -configuration Release -destination "generic/platform=macOS" SYMROOT="$PWD/build" COMPILER_INDEX_STORE_ENABLE=NO \
    CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO OTHER_CODE_SIGN_FLAGS="--timestamp" build -quiet

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$BUILT/Contents/Info.plist")
DMG="$OUT/$APP_NAME-$VERSION.dmg"

# Xcode signs Sparkle.framework but not the helpers inside it: sign them inside out with Developer ID,
# the hardened runtime and a secure timestamp (needed for notarization), then the app again
SPARKLE="$BUILT/Contents/Frameworks/Sparkle.framework"
sign() { codesign --force --sign "$IDENTITY" --options runtime --timestamp "$@"; }
sign "$SPARKLE/Versions/B/XPCServices/Installer.xpc"
sign --preserve-metadata=entitlements "$SPARKLE/Versions/B/XPCServices/Downloader.xpc"
sign "$SPARKLE/Versions/B/Autoupdate"
sign "$SPARKLE/Versions/B/Updater.app"
sign "$SPARKLE"
sign --preserve-metadata=entitlements "$BUILT"

codesign --verify --deep --strict --verbose=2 "$BUILT"

rm -rf "$OUT" && mkdir -p "$OUT/stage"
ditto "$BUILT" "$OUT/stage/$APP_NAME.app"
ln -s /Applications "$OUT/stage/Applications"
hdiutil create -volname "$APP_NAME $VERSION" -srcfolder "$OUT/stage" -fs HFS+ -format UDZO -ov "$DMG" -quiet
rm -rf "$OUT/stage"
codesign --sign "$IDENTITY" --timestamp "$DMG"

if (( ! SKIP_NOTARIZE )); then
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

# 2. Release notes: the Markdown notes as an HTML fragment next to the DMG; generate_appcast embeds it
NOTES="ai_docs/release/v$VERSION-notes.md"
if [[ -f "$NOTES" ]]; then
    python3 -I scripts/notes-to-html.py "$NOTES" > "$OUT/$APP_NAME-$VERSION.html"
else
    echo "warning: $NOTES not found, the update window will show no release notes" >&2
fi

# 3. appcast.xml with only this version, EdDSA signed, pointing at the DMG attached to the Release
"$SPARKLE_BIN/generate_appcast" --download-url-prefix "https://github.com/$REPO/releases/download/v$VERSION/" \
    --maximum-versions 1 -o "$OUT/appcast.xml" "$OUT"
grep -q 'sparkle:edSignature=' "$OUT/appcast.xml" || { echo "appcast.xml has no EdDSA signature" >&2; exit 1; }

shasum -a 256 "$DMG"
echo "$DMG"
echo "$OUT/appcast.xml"

# 4. The Release carries the DMG and appcast.xml; the app reads releases/latest/download/appcast.xml
if (( PUBLISH )); then
    gh release create "v$VERSION" -R "$REPO" --title "$APP_NAME $VERSION" --notes-file "$NOTES" "$DMG" "$OUT/appcast.xml"
else
    echo "To publish: gh release create v$VERSION -R $REPO --title \"$APP_NAME $VERSION\" --notes-file $NOTES $DMG $OUT/appcast.xml"
fi
