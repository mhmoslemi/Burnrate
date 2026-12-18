#!/bin/bash
# Packages build/Burnrate.app into a drag-to-install disk image: the app, a shortcut to /Applications and the app
# icon as the volume icon. Usage: Tools/make-dmg.sh [output.dmg]   (default: build/Burnrate.dmg)
set -euo pipefail
cd "$(dirname "$0")/.."
out=${1:-build/Burnrate.dmg}
[[ -d build/Burnrate.app ]] || ./build.sh

tmp=$(mktemp -d)
mnt=""
cleanup() { [[ -n "$mnt" ]] && hdiutil detach "$mnt" -quiet -force || true; rm -rf "$tmp"; }
trap cleanup EXIT

mkdir "$tmp/stage"
ditto build/Burnrate.app "$tmp/stage/Burnrate.app"
ln -s /Applications "$tmp/stage/Applications"

# Writable image first, so the volume can be flagged to show its custom icon, then compress it.
hdiutil create -volname Burnrate -srcfolder "$tmp/stage" -fs HFS+ -format UDRW -ov "$tmp/rw.dmg" -quiet
mnt=$(hdiutil attach "$tmp/rw.dmg" -nobrowse -noautoopen -readwrite | awk -F'\t' '/\/Volumes\// {print $NF}')
cp Resources/AppIcon.icns "$mnt/.VolumeIcon.icns"
SetFile -a C "$mnt"
hdiutil detach "$mnt" -quiet
mnt=""

mkdir -p "$(dirname "$out")"
hdiutil convert "$tmp/rw.dmg" -format UDZO -imagekey zlib-level=9 -ov -o "$out" -quiet
echo "Built $out"
