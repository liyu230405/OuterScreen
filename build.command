#!/bin/zsh
set -eu
DEST="${1:-${0:A:h}}"
DEST="${DEST:a}"
cd "${0:A:h}"
mkdir -p "$DEST"
if [[ -e "$DEST/外屏助手.app" || -L "$DEST/外屏助手.app" ]]; then
    echo "目标位置已有外屏助手.app，请选择一个空目录再编译。"
    exit 1
fi
BUILD="$(mktemp -d "${TMPDIR:-/tmp}/OuterScreen.XXXXXXXX")"
trap 'rm -rf -- "$BUILD"' EXIT
APP="$BUILD/外屏助手.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist"
sources=(Display.swift Policy.swift DDC.swift Keys.swift Brightness.swift Controller.swift Panel.swift main.swift)
if [[ "${BUILD_CONTROLS:-0}" == 1 ]]; then
    zsh ./ControlBuild.zsh "$APP" "$BUILD" "${sources[@]}"
else
    xcrun swiftc -swift-version 5 -target arm64-apple-macosx14.0 -O -whole-module-optimization \
        "${sources[@]}" -o "$APP/Contents/MacOS/OuterScreen"
fi
xcrun swiftc -swift-version 5 MakeIcon.swift -o "$BUILD/MakeIcon"
"$BUILD/MakeIcon" "$BUILD/AppIcon.iconset"
iconutil -c icns "$BUILD/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - --timestamp=none "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
ditto "$APP" "$DEST/外屏助手.app"
echo "已生成 $DEST/外屏助手.app"
