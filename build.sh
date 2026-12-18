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

echo "==> logos"
# Official logos from the installed Claude / ChatGPT apps; a missing one is skipped and the UI falls back to an initial.
CLAUDE_RES=/Applications/Claude.app/Contents/Resources
CHATGPT_RES=/Applications/ChatGPT.app/Contents/Resources
for bundle in "$APP" "$APPEX"; do
    res="$bundle/Contents/Resources"
    mkdir -p "$res"
    sips -s format png -Z 256 "$CLAUDE_RES/electron.icns" --out "$res/Claude.png" >/dev/null 2>&1 || echo "  no Claude app icon"
    cp "$CLAUDE_RES/TrayIconTemplate.png" "$res/ClaudeGlyph.png" 2>/dev/null || echo "  no Claude glyph"
    cp "$CLAUDE_RES/TrayIconTemplate@2x.png" "$res/ClaudeGlyph@2x.png" 2>/dev/null || true
    sips -Z 256 "$CHATGPT_RES/icon-codex-light.png" --out "$res/Codex.png" >/dev/null 2>&1 || echo "  no Codex app icon"
    cp "$CHATGPT_RES/Spot.app/Contents/Resources/Package_MainDotTranscript.bundle/Contents/Resources/codex.svg" \
       "$res/CodexGlyph.svg" 2>/dev/null || echo "  no Codex glyph"
done

echo "==> sign (ad-hoc)"
codesign --force --sign - --timestamp=none --entitlements "Resources/Widget.entitlements" "$APPEX"
codesign --force --sign - --timestamp=none "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
    DIR=/Applications; [[ -w "$DIR" ]] || DIR="$HOME/Applications"  # no admin rights: install for this user only
    DEST="$DIR/Burnrate.app"
    pkill -x Burnrate && sleep 1 || true  # let it exit before `open`, or LaunchServices fails with -600
    mkdir -p "$DIR"
    rm -rf "$DEST"
    ditto "$APP" "$DEST"
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST"
    pluginkit -a "$DEST/Contents/PlugIns/UsageWidget.appex"
    open "$DEST"
    echo "Installed $DEST"
fi
