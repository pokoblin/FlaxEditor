#!/bin/zsh
# Release 构建 FlaxEditor 并安装到 /Applications（无写权限时装到 ~/Applications），刷新 LaunchServices 注册后启动
set -euo pipefail

cd "$(dirname "$0")/.."
APP_NAME=FlaxEditor
BUILT="build/Release/$APP_NAME.app"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

if [[ -w /Applications ]]; then DEST_DIR=/Applications; else DEST_DIR="$HOME/Applications"; mkdir -p "$DEST_DIR"; fi
DEST="$DEST_DIR/$APP_NAME.app"

# 请已安装的实例正常退出（会自动保存），不强制结束；没退出（如有未保存文档在询问）就停下
if pgrep -f "$DEST/Contents/MacOS/$APP_NAME" >/dev/null; then
    osascript -e "tell application \"$DEST\" to quit" >/dev/null 2>&1 || true
    for _ in {1..40}; do pgrep -f "$DEST/Contents/MacOS/$APP_NAME" >/dev/null || break; sleep 0.25; done
    if pgrep -f "$DEST/Contents/MacOS/$APP_NAME" >/dev/null; then
        echo "FlaxEditor 还在运行（可能在询问是否保存），请处理后再运行本脚本" >&2
        exit 1
    fi
fi

xcodebuild -project "$APP_NAME.xcodeproj" -scheme "$APP_NAME" -configuration Release SYMROOT="$PWD/build" COMPILER_INDEX_STORE_ENABLE=NO build -quiet

rm -rf "$DEST"
ditto "$BUILT" "$DEST"
# 更新修改时间并重新注册，Finder 和程序坞才会换掉缓存里的旧图标
touch "$DEST"
"$LSREGISTER" -f "$DEST"

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$DEST/Contents/Info.plist")
echo "已安装 $APP_NAME $VERSION → $DEST"

if [[ "${1:-}" != "--no-launch" ]]; then open -a "$DEST"; fi
