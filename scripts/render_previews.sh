#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build --target WeComGroupDockCore
bin="$(swift build --show-bin-path)"
out=".build/ui-preview"
mkdir -p "$out/Dock.iconset"
swift scripts/Icon.swift "$out/Dock.iconset" "$out/icon_preview.png"
swiftc -parse-as-library -target "$(uname -m)-apple-macosx14.0" \
    -I "$bin" "$bin"/WeComGroupDockCore.build/*.swift.o \
    Sources/WeComGroupDock/{Views,Windowing}/*.swift scripts/Preview.swift \
    -lsqlite3 -o "$out/Preview"
exec "$out/Preview"
