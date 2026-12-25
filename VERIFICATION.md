# WeComGroupDock 4.0 verification

Verified on macOS 15.5 (arm64), Apple Swift 5.10, macOS SDK 14.4. The rebuilt signed bundle is `/Users/bruce/orca/projects/wecom-group-dock/dist/WeComGroupDock.app`, version 4.0, build 4.

## Results

| Check | Result |
| --- | --- |
| `swift build` | Passed |
| `./scripts/test.sh` | 50 passed, 0 failed, 0 skipped |
| `./scripts/build_app.sh` | Passed, arm64 Mach-O |
| `codesign --verify --deep --strict dist/WeComGroupDock.app` | Exit 0, ad-hoc signature |
| `plutil -lint dist/WeComGroupDock.app/Contents/Info.plist` | OK |
| Live read-only `--self-check` | Exit 0, no errors, 2 profiles, 23 groups, 11 pinned, 5 snapshot attachments, 854 cached files and 811 index records |
| `./scripts/render_previews.sh` | Five 2× PNGs generated and visually inspected |

The standalone Command Line Tools lack XCTest. SwiftPM reports a platform lookup warning. The test script compiled the same test bodies with the standalone runner. No Swift source warnings were reported. The original 42 tests passed along with eight new cases for window transitions, legacy settings and SQLite round-trip, hex color conversion, sidebar bounds, avatar joins and malformed records, grid geometry, and local MD5 cache filenames and URL validation.

## Window and glass checks

Opening the main window, settings or the reopen command hides the HUD. Opening the HUD orders out the main window, closes settings and uses accessory mode. Toggling the HUD off leaves the menu bar active. The tested state model drives these transitions. Source inspection confirmed a transparent non-opaque shadowed 920 × 580 pt main window with bounds 720 × 480 to 1320 × 820, disabled zoom and `.fullScreenNone`.

The split layout shares a single behind-window glass backdrop. A separate offscreen AppKit check located the actual resize handle at (264, 0) with size 8 × 580 pt. Synthetic mouse events moved it from 268 to 380 pt, with zero commits during drag and one on release. Width is bounded to 208–440 pt, reserving 440 pt for details. Visual preferences update immediately and coalesce writes without triggering a file scan.

## Avatar checks and privacy

Aggregate-only, read-only inspection of the newest local snapshot found member IDs at conversation field 5 → field 1. They join to root field 2 contact records via contact field 1. Contact field 12 carries the avatar URL. Conversation field 15 → field 18 has an image for every group in this snapshot, so the renderer prioritizes member collages and uses that group image when no member URLs are available. Missing images use deterministic default tiles.

A separate offline check using the compiled core and ImageIO decoded 161 of 191 selected member tile references from the local WeCom SDImageCache, across 22 of 23 groups. Repeated members may contribute multiple tiles. No real avatar or identifying string was exported. The GUI can fetch missing images only from the five HTTPS hosts listed in the README, with redirects disabled, four concurrent downloads, five-second timeouts, bounded image size and an app-owned disk cache. No live CDN requests were made during verification.

## Visual review

The standalone renderer uses actual SwiftUI views and in-memory synthetic avatar illustrations. It simulates wallpaper, title-bar controls and backdrop blending for offscreen AppKit rendering. I checked the light ocean and dark violet layouts, 4- and 9-member grids, default tiles, readable names, the progress bar, selected PPT filter, floating save dock, matching HUD and the settings color ring. The split has no black gap or overlapping controls in the rendered images.

- `/Users/bruce/orca/projects/wecom-group-dock/.build/ui-preview/main_light.png` (2040 × 1340)
- `/Users/bruce/orca/projects/wecom-group-dock/.build/ui-preview/main_dark.png` (2040 × 1340)
- `/Users/bruce/orca/projects/wecom-group-dock/.build/ui-preview/hud_expanded_dark.png` (952 × 1208)
- `/Users/bruce/orca/projects/wecom-group-dock/.build/ui-preview/settings_dark.png` (896 × 1156)
- `/Users/bruce/orca/projects/wecom-group-dock/.build/ui-preview/hud_collapsed_light.png` (880 × 296)

WeCom was running with Accessibility untrusted. The live diagnostic only read local data. Chat switching and downloads used mock fixtures. Offscreen checks do not confirm native WindowServer blur, physical cursor behavior, real Space transitions or live CDN availability.

## Command transcript

The profile prefix is redacted.

```text
$ swift --version
Apple Swift version 5.10 (swiftlang-5.10.0.13 clang-1500.3.9.4)
Target: arm64-apple-darwin24.5.0
exit 0
$ sw_vers -productVersion
15.5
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
[0/5] Write sources
[1/5] Write swift-version--1AB21518FC5DEDBE.txt
[3/17] Compiling WeComGroupDock QuickLookCoordinator.swift
[4/17] Compiling WeComGroupDock WeComGroupDockApp.swift
[5/17] Compiling WeComGroupDock WindowCoordinator.swift
[6/17] Compiling WeComGroupDock CompactMainWindowController.swift
[7/17] Compiling WeComGroupDock DestinationCardView.swift
[8/17] Compiling WeComGroupDock FloatingHUDView.swift
[9/17] Compiling WeComGroupDock MainSplitView.swift
[10/17] Compiling WeComGroupDock SettingsPopoverView.swift
[11/17] Compiling WeComGroupDock GroupDetailView.swift
[12/17] Compiling WeComGroupDock GroupSidebarView.swift
[13/17] Compiling WeComGroupDock SidebarSplitHandle.swift
[14/17] Compiling WeComGroupDock WeComGroupAvatarView.swift
[15/18] Compiling WeComGroupDock MenuBarController.swift
[16/19] Merging module WeComGroupDock
[16/19] Write Objects.LinkFileList
[17/19] Linking WeComGroupDock
[18/19] Applying WeComGroupDock
Build complete! (2.64s)
exit 0
$ ./scripts/test.sh
warning: could not determine XCTest paths: terminated(1): /usr/bin/xcrun --sdk macosx --show-sdk-platform-path output:
    xcrun: error: unable to lookup item 'PlatformPath' from command line tools installation
    xcrun: error: unable to lookup item 'PlatformPath' in SDK '/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk'
    
[0/1] Planning build
Building for debugging...
[0/1] Write swift-version--1AB21518FC5DEDBE.txt
Build complete! (0.48s)
warning: could not determine XCTest paths: terminated(1): /usr/bin/xcrun --sdk macosx --show-sdk-platform-path output:
    xcrun: error: unable to lookup item 'PlatformPath' from command line tools installation
    xcrun: error: unable to lookup item 'PlatformPath' in SDK '/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk'
    
PASS FileCategoryTests.classify
PASS FileCategoryTests.counts
PASS multi-select toggle, zero-count removal and all reset
PASS FileCategoryTests.filters
PASS WeComAutoCrawlerTests.progress
PASS WeComAutoCrawlerTests.saveProgress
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
Executed 50 tests, 0 failures, 0 skipped
exit 0
$ ./scripts/build_app.sh
warning: could not determine XCTest paths: terminated(1): /usr/bin/xcrun --sdk macosx --show-sdk-platform-path output:
    xcrun: error: unable to lookup item 'PlatformPath' from command line tools installation
    xcrun: error: unable to lookup item 'PlatformPath' in SDK '/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk'
    
[0/1] Planning build
Building for production...
[0/5] Write sources
[2/5] Write swift-version--1AB21518FC5DEDBE.txt
[4/6] Compiling WeComGroupDockCore FileAttributionEngine.swift
[5/7] Compiling WeComGroupDock DestinationCardView.swift
[5/7] Write Objects.LinkFileList
[6/7] Linking WeComGroupDock
Build complete! (10.87s)
warning: could not determine XCTest paths: terminated(1): /usr/bin/xcrun --sdk macosx --show-sdk-platform-path output:
    xcrun: error: unable to lookup item 'PlatformPath' from command line tools installation
    xcrun: error: unable to lookup item 'PlatformPath' in SDK '/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk'
    
/Users/bruce/orca/projects/wecom-group-dock/.build/bundle.RPkzGf4P/WeComGroupDock.app/Contents/Info.plist: OK
/Users/bruce/orca/projects/wecom-group-dock/.build/bundle.RPkzGf4P/WeComGroupDock.app: replacing existing signature
dist/WeComGroupDock.app/Contents/MacOS/WeComGroupDock: Mach-O 64-bit executable arm64
Built /Users/bruce/orca/projects/wecom-group-dock/dist/WeComGroupDock.app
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
{"accessibilityTrusted":false,"activeProfilePrefix":"[redacted]","cacheFileCount":854,"errors":[],"fatal":false,"groupCount":23,"indexRecordCount":811,"pinnedGroupCount":11,"profileCount":2,"snapshotAttachmentCount":5,"weComRunning":true}
exit 0
$ ./scripts/render_previews.sh
warning: could not determine XCTest paths: terminated(1): /usr/bin/xcrun --sdk macosx --show-sdk-platform-path output:
    xcrun: error: unable to lookup item 'PlatformPath' from command line tools installation
    xcrun: error: unable to lookup item 'PlatformPath' in SDK '/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk'
    
[0/1] Planning build
Building for debugging...
[0/1] Write swift-version--1AB21518FC5DEDBE.txt
Build complete! (1.03s)
warning: could not determine XCTest paths: terminated(1): /usr/bin/xcrun --sdk macosx --show-sdk-platform-path output:
    xcrun: error: unable to lookup item 'PlatformPath' from command line tools installation
    xcrun: error: unable to lookup item 'PlatformPath' in SDK '/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk'
    
/Users/bruce/orca/projects/wecom-group-dock/.build/ui-preview/main_light.png
/Users/bruce/orca/projects/wecom-group-dock/.build/ui-preview/main_dark.png
/Users/bruce/orca/projects/wecom-group-dock/.build/ui-preview/settings_dark.png
/Users/bruce/orca/projects/wecom-group-dock/.build/ui-preview/hud_expanded_dark.png
/Users/bruce/orca/projects/wecom-group-dock/.build/ui-preview/hud_collapsed_light.png
exit 0
```
