#!/bin/zsh
# Release 构建 FlaxEditor 并安装到 /Applications（无写权限时装到 ~/Applications），刷新 LaunchServices 注册后启动
set -euo pipefail

cd "$(dirname "$0")/.."
APP_NAME=FlaxEditor
BUILT="build/Release/$APP_NAME.app"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

if [[ -w /Applications ]]; then DEST_DIR=/Applications; else DEST_DIR="$HOME/Applications"; mkdir -p "$DEST_DIR"; fi
DEST="$DEST_DIR/$APP_NAME.app"

# 退出正在运行的实例
if pgrep -x "$APP_NAME" >/dev/null; then
    osascript -e "quit app \"$APP_NAME\"" >/dev/null 2>&1 || true
    for _ in {1..20}; do pgrep -x "$APP_NAME" >/dev/null || break; sleep 0.25; done
    pkill -x "$APP_NAME" 2>/dev/null || true
fi

xcodebuild -project "$APP_NAME.xcodeproj" -scheme "$APP_NAME" -configuration Release SYMROOT="$PWD/build" COMPILER_INDEX_STORE_ENABLE=NO build -quiet

rm -rf "$DEST"
ditto "$BUILT" "$DEST"
"$LSREGISTER" -f "$DEST"

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$DEST/Contents/Info.plist")
echo "已安装 $APP_NAME $VERSION → $DEST"

if [[ "${1:-}" != "--no-launch" ]]; then open -a "$DEST"; fi
