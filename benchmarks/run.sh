#!/bin/zsh
# Compares FlaxEditor and CotEditor on launch time, large-file opening and memory.
#
# Usage: benchmarks/run.sh [FlaxEditor.app] [CotEditor.app]
#   defaults: /Applications/FlaxEditor.app and /Applications/CotEditor.app
#   RUNS=5 sets the number of measured runs per case (after one warm-up run).
#
# Each app is measured through a copy with its own bundle identifier, re-signed ad hoc, so the
# installed apps, their settings, open documents and saved window state are never touched. Copies
# start with default settings, run in the background and are quit after every run. At the end the
# copies are unregistered and deleted, together with the preferences and sandbox containers they made.
set -euo pipefail

HERE=${0:A:h}
FLAX_SRC=${1:-/Applications/FlaxEditor.app}
COT_SRC=${2:-/Applications/CotEditor.app}
RUNS=${RUNS:-5}
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
FLAX_ID=local.flaxeditor.FlaxEditor.benchmark
COT_ID=com.coteditor.CotEditor.benchmark

WORK=$(mktemp -d -t flax-bench)
RESULTS="$HERE/results-$(date +%Y%m%d-%H%M%S).txt"

cleanup() {
    for id in $FLAX_ID $COT_ID; do osascript -e "tell application id \"$id\" to quit saving no" >/dev/null 2>&1 || true; done
    for app in "$WORK"/*.app(N); do "$LSREGISTER" -u "$app" >/dev/null 2>&1 || true; done
    rm -rf "$WORK"
    for id in $FLAX_ID $COT_ID; do
        defaults delete "$id" >/dev/null 2>&1 || true
        rm -rf ~/Library/Containers/$id ~/Library/Preferences/$id.plist \
               ~/Library/Saved\ Application\ State/$id.savedState ~/Library/Caches/$id ~/Library/HTTPStorages/$id
    done
}
trap cleanup EXIT INT TERM

# make_copy <source app> <destination> <bundle id>
make_copy() {
    ditto "$1" "$2"
    rm -rf "$2/Contents/_MASReceipt"
    plutil -replace CFBundleIdentifier -string "$3" "$2/Contents/Info.plist"
    # Keep the app's own entitlements (sandbox, hardened runtime options) except the ones tied to the
    # developer's team and provisioning profile (iCloud, application identifier), which an ad hoc
    # signature cannot carry.
    codesign -d --entitlements - --xml "$1" > "$WORK/ent.plist" 2>/dev/null || true
    python3 - "$WORK/ent.plist" <<'EOF'
import plistlib, sys
path = sys.argv[1]
try:
    ent = plistlib.load(open(path, "rb"))
except Exception:
    ent = {}
ent = {k: v for k, v in ent.items() if not (k.startswith("com.apple.developer.") or k == "com.apple.application-identifier")}
plistlib.dump(ent, open(path, "wb"))
EOF
    codesign --force --sign - --options runtime --entitlements "$WORK/ent.plist" "$2" 2>/dev/null
}

echo "Preparing copies and test files in $WORK"
make_copy "$FLAX_SRC" "$WORK/FlaxEditor.app" $FLAX_ID
make_copy "$COT_SRC" "$WORK/CotEditor.app" $COT_ID
python3 "$HERE/make_fixtures.py" "$WORK/fixtures" >/dev/null
swiftc -O -o "$WORK/measure" "$HERE/measure.swift"

{
    echo "# $(date '+%Y-%m-%d %H:%M')"
    echo "machine: $(sysctl -n hw.model), $(sysctl -n machdep.cpu.brand_string), $(( $(sysctl -n hw.memsize) / 1073741824 )) GB"
    echo "macOS: $(sw_vers -productVersion) ($(sw_vers -buildVersion))"
    for app in "$FLAX_SRC" "$COT_SRC"; do
        name=${app:t:r}
        ver=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist")
        size=$(du -sk "$app" | cut -f1)
        echo "$name $ver: bundle $(( size / 1024 )) MB"
    done
    echo "runs per case: $RUNS (median) after 1 warm-up run; 50 MB files: up to 3 runs, no warm-up"
} | tee "$RESULTS"

CASES=(${=CASES:-- small.swift code-1mb.swift code-10mb.swift code-50mb.swift text-1mb.txt text-10mb.txt text-50mb.txt})
for file in $CASES; do
    for name in FlaxEditor CotEditor; do
        if [[ $file == - ]]; then target=-; else target="$WORK/fixtures/$file"; fi
        # 50 MB files take minutes in some cases: no warm-up and at most 3 runs there.
        runs=$RUNS
        if [[ $file == *50mb* ]]; then (( runs > 3 )) && runs=3
        else "$WORK/measure" "$WORK/$name.app" "$target" 1 "$name warm-up" >/dev/null 2>&1 || true; fi
        "$WORK/measure" "$WORK/$name.app" "$target" "$runs" "$name" | tee -a "$RESULTS" | grep SUMMARY
    done
done
echo "Results saved to $RESULTS"
