# WeComGroupDock 4.1 verification

Tested on macOS 27.3.1 (26C91), Apple Silicon, Apple Swift 5.10 and SDK 14.4. The minimum deployment target remains macOS 14. The signed version 4.1 build 5 bundle is `dist/WeComGroupDock.app`.

## Results

| Check | Result |
| --- | --- |
| `swift build` | Passed |
| `./scripts/test.sh` | 52 passed, 0 failed, 0 skipped |
| `./scripts/render_previews.sh` | Passed. Inspected the icon sheet, three window compositions, settings and both HUD modes |
| `./scripts/build_app.sh` | Passed, arm64 Mach-O with Dock.icns |
| `codesign --verify --deep --strict dist/WeComGroupDock.app` | Exit 0, ad-hoc signature |
| `plutil -lint dist/WeComGroupDock.app/Contents/Info.plist` | OK |
| Live read-only `--self-check` | **Exit 1 on two runs.** No readable WeCom account in this process |

The WeCom Profiles directory existed. macOS denied a read-only directory listing with EPERM (Operation not permitted). The diagnostic reported WeCom was not running and Accessibility was untrusted. The zero counts are inconclusive. The process could not reach live snapshot parsing, file scanning or index reading. Permissions and WeCom data were left unchanged. Repeat the command below from a context with authorized WeCom app data access and a signed-in profile to confirm live counts.

The Command Line Tools lack XCTest. SwiftPM emitted its platform lookup warning, and the test script used the standalone runner for the same test bodies. No Swift source warnings appeared. All 50 existing tests passed. The two new tests cover macOS 14.4, 15.5, 26.0 and 27.3.1, adjusted titlebar metrics, zoom round trips, negative display origins and clamping to small screens.

## Native window measurements

The preview driver instantiated real 920 × 580 pt DockWindow instances on macOS 27.3.1. Runtime detection returned `unifiedLiquidGlass`. Both heights measured by `frame.height - contentLayoutRect.maxY` were stable before and after presentation. Native button origins below are measured in points from the upper left of each window. Each button frame was 14 × 16 pt.

| Configuration | Height | Red origin | Yellow origin | Green origin | Sidebar top | Right toolbar |
| --- | ---: | --- | --- | --- | ---: | ---: |
| Compact without toolbar | 28 | (9, 6) | (29, 6) | (49, 6) | 38 | 48 |
| Unified with empty toolbar | 52 | (19, 18) | (39, 18) | (59, 18) | 56 | 52 |

All six buttons were enabled. Hit testing at Settings reached the SwiftUI host in each window. The unified layout increases the nominal 54 pt sidebar inset to 56 pt to maintain 4 pt clearance. Two programmatic clicks on the native green button produced 1220 × 760 pt and then 920 × 580 pt. The fullscreen flag stayed false. Both windows use `.fullScreenNone`, and DockWindow ignores fullscreen requests.

## Icon and preview inspection

The Display P3 artwork uses a 1024 pt superellipse master rendered at 2×, a four-tile crystal cluster and a concave glass cradle. The sheet reads exported PNGs at 512, 128, 64 and 32 pixels at 1:1 on light and dark backgrounds. The mint tile, white cluster and curved lip remain distinguishable at the two smallest sizes. All ten input PNGs reported Display P3 via `sips -g profile`. The bundled `dist/WeComGroupDock.app/Contents/Resources/Dock.icns` unpacked successfully with iconutil. Its 16 and 32 pt 1× legacy representations unpack as sRGB, while the other eight retained Display P3.

The offscreen previews use the application’s SwiftUI views with synthetic data, a simulated wallpaper and drawn traffic lights positioned from the measured AppKit centers. The native window checks above run separately. The compact configuration was exercised on the same Mac. No physical macOS 14 or 15 host was tested. The 20 pt and 12 pt window outlines, search insets and top controls show clear separation in the inspected previews.

- `.build/ui-preview/icon_preview.png`
- `.build/ui-preview/main_macos27_light.png`
- `.build/ui-preview/main_macos27_dark.png`
- `.build/ui-preview/main_legacy_light.png`
- `.build/ui-preview/settings_dark.png`
- `.build/ui-preview/hud_expanded_dark.png`
- `.build/ui-preview/hud_collapsed_light.png`

## Command transcript

```text
$ swift --version
Apple Swift version 5.10 (swiftlang-5.10.0.13 clang-1500.3.9.4)
Target: arm64-apple-darwin27.3.0
exit 0
$ sw_vers
ProductName:		macOS
ProductVersion:		27.3.1
BuildVersion:		26C91
exit 0
$ xcrun --show-sdk-version
14.4
exit 0
$ swift build
warning: could not determine XCTest paths: terminated(1): /usr/bin/xcrun --sdk macosx --show-sdk-platform-path output:
    xcrun: error: unable to lookup item 'PlatformPath' from command line tools installation
    xcrun: error: unable to lookup item 'PlatformPath' in SDK '/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk'

[0/1] Planning build
Building for debugging...
[0/3] Write swift-version--1AB21518FC5DEDBE.txt
Build complete! (0.85s)
exit 0
$ ./scripts/test.sh
warning: could not determine XCTest paths: terminated(1): /usr/bin/xcrun --sdk macosx --show-sdk-platform-path output:
    xcrun: error: unable to lookup item 'PlatformPath' from command line tools installation
    xcrun: error: unable to lookup item 'PlatformPath' in SDK '/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk'

[0/1] Planning build
Building for debugging...
[0/1] Write swift-version--1AB21518FC5DEDBE.txt
Build complete! (0.47s)
warning: could not determine XCTest paths: terminated(1): /usr/bin/xcrun --sdk macosx --show-sdk-platform-path output:
    xcrun: error: unable to lookup item 'PlatformPath' from command line tools installation
    xcrun: error: unable to lookup item 'PlatformPath' in SDK '/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk'

PASS FileCategoryTests.classify
PASS FileCategoryTests.counts
PASS multi-select toggle, zero-count removal and all reset
PASS FileCategoryTests.filters
PASS WeComAutoCrawlerTests.progress
PASS WeComAutoCrawlerTests.saveProgress
PASS Adaptive chrome and measured titlebar
PASS Non-fullscreen zoom and display bounds
PASS PresentationTests.windows
PASS PresentationTests.settings
PASS PresentationTests.colors
PASS PresentationTests.width
PASS PresentationTests.avatars
PASS PresentationTests.malformed
PASS PresentationTests.geometry
PASS PresentationTests.cache
PASS group filtering and file metadata
PASS truncated, malformed and shifted frames
PASS non-file and unsafe attachments
PASS cache enumeration retry and persistent failure
PASS profile discovery
PASS Office lock files and Windows metadata
PASS sanitized read-only diagnostic and fatal parse handling
PASS FSEvents snapshot, cache, index and destination
PASS file-only index, cache filters and hash fallback
PASS content, recursive folders and rename
PASS Unicode, name/size priority and conflicts
PASS folder independence and deletion
PASS rename, skip, overwrite, original intact
PASS checksum and size rejection with cleanup
PASS live edited cache copy and renamed match
PASS unsafe targets and traversal
PASS SQLite reopening and profile isolation
PASS snapshot and cache reconciliation
PASS legacy SQLite JSON preferences
PASS full and partial crawl replacement
PASS group title normalization
PASS WeCom formatted sizes and rounding
PASS version assignment, Unicode and case fallback
PASS stable cloud IDs and frame deduplication
PASS cloud destination statuses and conflicts
PASS adaptive sidebar finds missed row and all 250 positions
PASS sidebar step bounds and full sweep for missing group
PASS AX selection, lazy rebound, top signature and stable probes
PASS header mismatch and safety budget
PASS file row extraction and non-file rejection
PASS switch cancellation interrupts history wait
PASS cloud staging, fallback click, default and Save As
PASS mixed batch saves local first and continues past expired file
PASS growing partial renews timeout and blocks early copy
PASS WeDrive expiry and timeout
PASS download, bookmark, copy, relaunch and Finder deletion
Executed 52 tests, 0 failures, 0 skipped
exit 0
$ ./scripts/build_app.sh
warning: could not determine XCTest paths: terminated(1): /usr/bin/xcrun --sdk macosx --show-sdk-platform-path output:
    xcrun: error: unable to lookup item 'PlatformPath' from command line tools installation
    xcrun: error: unable to lookup item 'PlatformPath' in SDK '/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk'

[0/1] Planning build
Building for production...
[0/4] Write sources
[2/4] Write swift-version--1AB21518FC5DEDBE.txt
[4/5] Compiling WeComGroupDockCore FileAttributionEngine.swift
[5/6] Compiling WeComGroupDock DestinationCardView.swift
[5/7] Write Objects.LinkFileList
[6/7] Linking WeComGroupDock
Build complete! (9.26s)
warning: could not determine XCTest paths: terminated(1): /usr/bin/xcrun --sdk macosx --show-sdk-platform-path output:
    xcrun: error: unable to lookup item 'PlatformPath' from command line tools installation
    xcrun: error: unable to lookup item 'PlatformPath' in SDK '/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk'

.build/bundle.QEtoy3R3/WeComGroupDock.app/Contents/Info.plist: OK
.build/bundle.QEtoy3R3/WeComGroupDock.app: replacing existing signature
dist/WeComGroupDock.app/Contents/MacOS/WeComGroupDock: Mach-O 64-bit executable arm64
Built dist/WeComGroupDock.app
exit 0
$ codesign --verify --deep --strict dist/WeComGroupDock.app
exit 0
$ plutil -lint dist/WeComGroupDock.app/Contents/Info.plist
dist/WeComGroupDock.app/Contents/Info.plist: OK
exit 0
$ file dist/WeComGroupDock.app/Contents/MacOS/WeComGroupDock
dist/WeComGroupDock.app/Contents/MacOS/WeComGroupDock: Mach-O 64-bit executable arm64
exit 0
$ dist/WeComGroupDock.app/Contents/MacOS/WeComGroupDock --self-check
{"accessibilityTrusted":false,"activeProfilePrefix":"","cacheFileCount":0,"errors":["未找到可读的企微账号，请检查登录状态和容器权限。"],"fatal":true,"groupCount":0,"indexRecordCount":0,"pinnedGroupCount":0,"profileCount":0,"snapshotAttachmentCount":0,"weComRunning":false}
exit 1
$ ./scripts/render_previews.sh
warning: could not determine XCTest paths: terminated(1): /usr/bin/xcrun --sdk macosx --show-sdk-platform-path output:
    xcrun: error: unable to lookup item 'PlatformPath' from command line tools installation
    xcrun: error: unable to lookup item 'PlatformPath' in SDK '/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk'

[0/1] Planning build
Building for debugging...
[0/1] Write swift-version--1AB21518FC5DEDBE.txt
Build complete! (0.94s)
warning: could not determine XCTest paths: terminated(1): /usr/bin/xcrun --sdk macosx --show-sdk-platform-path output:
    xcrun: error: unable to lookup item 'PlatformPath' from command line tools installation
    xcrun: error: unable to lookup item 'PlatformPath' in SDK '/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk'

Runtime 27.3.1 unifiedLiquidGlass
legacyCompact initial 28.0 live 28.0 frame (920.0, 580.0) buttons [(9.0, 6.0, 14.0, 16.0), (29.0, 6.0, 14.0, 16.0), (49.0, 6.0, 14.0, 16.0)] enabled [true, true, true]
Settings hit test reached SwiftUI
unifiedLiquidGlass initial 52.0 live 52.0 frame (920.0, 580.0) buttons [(19.0, 18.0, 14.0, 16.0), (39.0, 18.0, 14.0, 16.0), (59.0, 18.0, 14.0, 16.0)] enabled [true, true, true]
Settings hit test reached SwiftUI
Zoom (1220.0, 760.0), fullscreen false
Zoom (920.0, 580.0), fullscreen false
.build/ui-preview/main_macos27_light.png
.build/ui-preview/main_macos27_dark.png
.build/ui-preview/main_legacy_light.png
.build/ui-preview/settings_dark.png
.build/ui-preview/hud_expanded_dark.png
.build/ui-preview/hud_collapsed_light.png
exit 0
```
