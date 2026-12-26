#!/bin/zsh
# Called by build.command in place of the host swiftc command.
# Arguments: path to staging .app, path to temp build directory, host source files.
set -eu
app="$1"; build="$2"; shift 2
extension="$app/Contents/PlugIns/ScreenControls.appex"
src="${0:A:h}/Controls.swift"
sdk=$(xcrun --show-sdk-path)
tools="$(xcode-select -p)/Toolchains/XcodeDefault.xctoolchain"
version=$(xcodebuild -version | awk '/Build version/{print $3}')
mkdir -p "$extension/Contents/MacOS" "$extension/Contents/Resources"
echo '["AppIntent","ControlWidget","WidgetBundle"]' > "$build/IntentProtocols.json"
compile() {
    local bundle=$1 module=$2 os=$3; shift 3
    local file="$bundle/Contents/MacOS/$module" base="$build/$module"
    local id=$(plutil -extract CFBundleIdentifier raw "$bundle/Contents/Info.plist")
    print -r -- "$src" > "$base.sources"
    print -r -- "$base.swiftconstvalues" > "$base.values"
    xcrun swiftc -swift-version 5 -target "arm64-apple-macosx$os" -O -whole-module-optimization \
        -module-name "$module" -emit-const-values-path "$base.swiftconstvalues" \
        -Xfrontend -const-gather-protocols-file -Xfrontend "$build/IntentProtocols.json" \
        "$@" "$src" -o "$file"
    xcrun appintentsmetadataprocessor --output "$bundle/Contents/Resources" --module-name "$module" \
        --toolchain-dir "$tools" --sdk-root "$sdk" --xcode-version "$version" --platform-family macOS \
        --deployment-target "$os" --target-triple "arm64-apple-macosx$os" --source-file-list "$base.sources" \
        --swift-const-vals-list "$base.values" --bundle-identifier "$id" --binary-file "$file" \
        --compile-time-extraction --deployment-aware-processing
    grep -q ExternalLightStep "$bundle/Contents/Resources/Metadata.appintents/extract.actionsdata"
}
value() { plutil -extract "$1" raw "$app/Contents/Info.plist"; }
cat > "$extension/Contents/Info.plist" <<XML
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$(value CFBundleIdentifier).ScreenControls</string>
<key>CFBundleName</key><string>ScreenControls</string>
<key>CFBundleDisplayName</key><string>外屏助手</string>
<key>CFBundleDevelopmentRegion</key><string>zh-Hans</string>
<key>CFBundleExecutable</key><string>ScreenControls</string>
<key>CFBundlePackageType</key><string>XPC!</string>
<key>CFBundleVersion</key><string>$(value CFBundleVersion)</string>
<key>CFBundleShortVersionString</key><string>$(value CFBundleShortVersionString)</string>
<key>CFBundleSupportedPlatforms</key><array><string>MacOSX</string></array>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>NSExtension</key><dict><key>NSExtensionPointIdentifier</key><string>com.apple.widgetkit-extension</string></dict>
</dict></plist>
XML
echo '<plist version="1.0"><dict><key>com.apple.security.app-sandbox</key><true/></dict></plist>' > "$build/control.entitlements"
compile "$extension" ScreenControls 26.0 -parse-as-library -application-extension -D WIDGET_EXTENSION -Xlinker -e -Xlinker _NSExtensionMain
codesign --force --sign - --timestamp=none --entitlements "$build/control.entitlements" "$extension"
compile "$app" OuterScreen "$(value LSMinimumSystemVersion)" "$@"
