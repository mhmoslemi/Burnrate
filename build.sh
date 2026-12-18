#!/bin/bash
# Builds build/Burnrate.app (app + widget extension). `./build.sh --install` also installs and opens it.
set -euo pipefail
cd "$(dirname "$0")"

command -v swiftc >/dev/null || { echo "swiftc not found. Install the Command Line Tools: xcode-select --install"; exit 1; }
SWIFT_FLAGS=(-target "$(uname -m)-apple-macos14.0" -swift-version 5 -parse-as-library -O)  # native arch: arm64 or x86_64

WIDGET_FLAGS=(-application-extension -Xlinker -e -Xlinker _NSExtensionMain)  # start in Foundation like Xcode-built extensions; WidgetKit finds @main from there

APP="build/Burnrate.app"
APPEX="$APP/Contents/PlugIns/UsageWidget.appex"

rm -rf "build"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/PlugIns" "$APPEX/Contents/MacOS"

echo "==> app"
swiftc "${SWIFT_FLAGS[@]}" Sources/Shared/*.swift Sources/App/*.swift -o "$APP/Contents/MacOS/Burnrate"
cp "Resources/App-Info.plist" "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources" && cp "Resources/AppIcon.icns" "$APP/Contents/Resources/"

echo "==> widget"
swiftc "${SWIFT_FLAGS[@]}" "${WIDGET_FLAGS[@]}" Sources/Shared/*.swift Sources/Widget/*.swift -o "$APPEX/Contents/MacOS/UsageWidget"
cp "Resources/Widget-Info.plist" "$APPEX/Contents/Info.plist"

echo "==> sign (ad-hoc)"
codesign --force --sign - --timestamp=none --entitlements "Resources/Widget.entitlements" "$APPEX"
codesign --force --sign - --timestamp=none "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
    DIR=/Applications; [[ -w "$DIR" ]] || DIR="$HOME/Applications"  # no admin rights: install for this user only
    DEST="$DIR/Burnrate.app"
    pkill -x Burnrate && sleep 1 || true  # let it exit before `open`, or LaunchServices fails with -600
    pkill -x UsageWidget || true  # macOS keeps the old widget process alive; make it load the new build
    mkdir -p "$DIR"
    rm -rf "$DEST"
    ditto "$APP" "$DEST"
    # Several copies with the same bundle ID (this build folder, a mounted DMG, the Trash) can leave the widget
    # registered nowhere, so drop the build copy and explicitly elect the installed widget.
    LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
    "$LSREGISTER" -u "$APP" || true
    "$LSREGISTER" -f "$DEST"
    pluginkit -a "$DEST/Contents/PlugIns/UsageWidget.appex"
    pluginkit -e use -i io.github.mhmoslemi.Burnrate.Widget
    open "$DEST"
    echo "Installed $DEST"
fi
