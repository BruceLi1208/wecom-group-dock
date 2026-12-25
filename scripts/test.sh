#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if xcrun --find xctest >/dev/null 2>&1; then
    exec swift test
fi

# Apple's standalone Command Line Tools omit XCTest. Compile the same test bodies
# as a small throwing executable, linked to the debug core built by SwiftPM.
swift build --target WeComGroupDockCore
bin="$(swift build --show-bin-path)"
swiftc -parse-as-library -DLOCAL_TEST_RUNNER -target "$(uname -m)-apple-macosx14.0" \
    -I "$bin" "$bin"/WeComGroupDockCore.build/*.swift.o \
    Tests/WeComGroupDockTests/*.swift -lsqlite3 -o "$bin/LocalTests"
exec "$bin/LocalTests"
