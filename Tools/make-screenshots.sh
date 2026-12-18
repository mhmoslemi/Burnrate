#!/bin/bash
# Regenerates the README images in docs/ from the real app and widget views (see Tools/screenshots.swift).
# Logos come from ~/Library/Application Support/Burnrate/Logos, so run Burnrate once first.
# Then bump the ?v= on the README's image links: browsers and GitHub cache images by URL.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# The renderer has its own entry point, so drop the app's and the widget's @main.
sed 's/^@main$//' Sources/App/BurnrateApp.swift > "$tmp/BurnrateApp.swift"
sed 's/^@main$//' Sources/Widget/UsageWidget.swift > "$tmp/UsageWidget.swift"
cp Tools/screenshots.swift "$tmp/main.swift"
sources=(); for f in Sources/App/*.swift Sources/Widget/*.swift; do
    [[ $f == */BurnrateApp.swift || $f == */UsageWidget.swift ]] || sources+=("$f"); done
swiftc -target "$(uname -m)-apple-macos14.0" -swift-version 5 -O \
    Sources/Shared/*.swift "${sources[@]}" "$tmp/BurnrateApp.swift" "$tmp/UsageWidget.swift" "$tmp/main.swift" \
    -o "$tmp/screenshots"
"$tmp/screenshots"
