#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product WeComGroupDock
bin="$(swift build -c release --show-bin-path)"
mkdir -p dist
stage="$(mktemp -d "$PWD/.build/bundle.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/WeComGroupDock.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 755 "$bin/WeComGroupDock" "$app/Contents/MacOS/WeComGroupDock"
install -m 644 scripts/Info.plist "$app/Contents/Info.plist"
mkdir "$stage/Dock.iconset"
swift scripts/Icon.swift "$stage/Dock.iconset"
iconutil -c icns "$stage/Dock.iconset" -o "$app/Contents/Resources/Dock.icns"
plutil -lint "$app/Contents/Info.plist"
codesign --force --deep --sign - "$app"
codesign --verify --deep --strict "$app"
rm -rf dist/WeComGroupDock.app
mv "$app" dist/
file dist/WeComGroupDock.app/Contents/MacOS/WeComGroupDock
echo "Built $PWD/dist/WeComGroupDock.app"
