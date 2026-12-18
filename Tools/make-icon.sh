#!/bin/bash
# Regenerates Resources/AppIcon.icns and docs/icon.png from Tools/make-icon.swift.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
swift Tools/make-icon.swift "$tmp/icon.png"
mkdir -p "$tmp/AppIcon.iconset" docs
for s in 16 32 128 256 512; do
    sips -z $s $s "$tmp/icon.png" --out "$tmp/AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
    sips -z $((s * 2)) $((s * 2)) "$tmp/icon.png" --out "$tmp/AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$tmp/AppIcon.iconset" -o Resources/AppIcon.icns
sips -z 512 512 "$tmp/icon.png" --out docs/icon.png >/dev/null
rm -rf "$tmp"
echo "Updated Resources/AppIcon.icns and docs/icon.png"
