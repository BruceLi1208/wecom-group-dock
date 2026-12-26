import Foundation
@testable import WeComGroupDockCore

enum PresentationTests {
    static func chrome() throws {
        for (major, minor, patch) in [(14, 4, 0), (15, 5, 0), (26, 0, 0), (27, 3, 1)] {
            let profile = MacOSChromeProfile.detect(.init(majorVersion: major, minorVersion: minor, patchVersion: patch))
            let unified = major >= 26
            try check(profile.style == (unified ? .unifiedLiquidGlass : .legacyCompact))
            try check(profile.useUnifiedToolbar == unified)
            try check(profile.defaultTitlebarHeight == (unified ? 52 : 28))
            try check(profile.sidebarTopPadding == (unified ? 54 : 38))
            try check(profile.rightToolbarHeight == (unified ? 52 : 48))
            try check(profile.cardCornerRadius == (unified ? 16 : 14))
            try check(profile.sidebarRowCornerRadius == (unified ? 12 : 10))
            try check(profile.floatingDockCornerRadius == (unified ? 20 : 18))
            try check(profile.windowPreviewCornerRadius == (unified ? 20 : 12))
            for height in [-1.0, 0, 24, Double.nan, Double.infinity] {
                try check(profile.adjusted(liveTitlebarHeight: height) == profile)
            }
            let measured = profile.adjusted(liveTitlebarHeight: 57.5)
            try check(measured.sidebarTopPadding == 61.5 && measured.rightToolbarHeight == 57.5)
            try check(measured.adjusted(liveTitlebarHeight: 28) == measured)
            try check(measured.style == profile.style)
        }
        try check(MacOSChromeProfile.detect().useUnifiedToolbar == (ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26))
    }

    static func zoom() throws {
        let visible = CGRect(x: -1600, y: 40, width: 1600, height: 920)
        let start = CGRect(x: -1260, y: 210, width: 920, height: 580)
        let large = WindowZoomTarget.nextFrame(current: start, visible: visible)
        try check(large == CGRect(x: -1410, y: 120, width: 1220, height: 760))
        try check(WindowZoomTarget.nextFrame(current: large, visible: visible) == start)
        try check(WindowZoomTarget.nextFrame(current: large.insetBy(dx: 1, dy: 1), visible: visible) == start)
        let edge = WindowZoomTarget.nextFrame(current: start.offsetBy(dx: -500, dy: 500), visible: visible)
        try check(edge.minX == visible.minX && edge.maxY == visible.maxY && visible.contains(edge))
        let small = CGRect(x: 200, y: 48, width: 1100, height: 700)
        let fitted = WindowZoomTarget.nextFrame(current: start, visible: small)
        try check(fitted == small && WindowZoomTarget.nextFrame(current: fitted, visible: small).size == start.size)
        try check(WindowZoomTarget.nextFrame(current: start, visible: .zero) == start)
        let custom = WindowZoomTarget.nextFrame(current: start, visible: visible, defaultSize: CGSize(width: 780, height: 520),
                                                expandedSize: start.size)
        try check(custom.size == CGSize(width: 780, height: 520) && visible.contains(custom))
    }

    static func windows() throws {
        var state = WindowPresentationState.hidden
        state.apply(.openMain)
        try check(state == .main)
        state.apply(.openHUD)
        try check(state == .hud)
        state.apply(.openMain)
        try check(state == .main)
        state.apply(.toggleHUD)
        try check(state == .hud)
        state.apply(.toggleHUD)
        try check(state == .hidden)
        state.apply(.toggleHUD)
        state.apply(.openHUD)
        state.apply(.closeMain)
        try check(state == .hud)
        state.apply(.openMain)
        state.apply(.closeMain)
        try check(state == .hidden)
    }

    static func settings() throws {
        let decoder = JSONDecoder()
        for legacy in ["{}", #"{"recursive":false,"follow":false,"accessibility":true,"policy":"跳过同名文件"}"#,
                       #"{"profile":"one","managerPreference":false}"#] {
            let old = try decoder.decode(AppSettings.self, from: Data(legacy.utf8))
            try check(old.appearance == .system && old.themePreset == .system && old.customAccentHex == "#0A84FF")
            try check(old.translucency == .balanced && old.sidebarWidth == 268)
            if legacy.contains("recursive") { try check(!old.recursive && !old.follow && old.policy == .skip) }
            if legacy.contains("profile") { try check(old.profile == "one" && !old.keepManagerInBackground) }
        }
        var prefs = AppSettings()
        prefs.appearance = .dark
        prefs.themePreset = .custom
        prefs.customAccentHex = "#EE00FF"
        prefs.translucency = .frosted
        prefs.sidebarWidth = 381.5
        prefs.recursive = false
        let fixture = try Fixture()
        try fixture.db.put(prefs, key: "settings")
        let copy = try AppDatabase(url: fixture.store).get("settings", fallback: AppSettings())
        try check(copy.appearance == .dark && copy.themePreset == .custom && copy.customAccentHex == "#EE00FF")
        try check(copy.translucency == .frosted && copy.sidebarWidth == 381.5 && !copy.recursive)
    }

    static func colors() throws {
        try check(HexColor("aAbBcC").hex == "#AABBCC")
        try check(HexColor("#00FFff").green == 1 && HexColor("#00FFff").red == 0)
        try check(HexColor.format(red: 0, green: 0.5, blue: 2) == "#0080FF")
        for input in ["", "#123", "#CCDDZZ", "#FFFFFF00", "##112233", "-11111"] {
            try check(HexColor(input).hex == "#0A84FF")
        }
    }

    static func width() throws {
        try check(AppSettings.clampedWidth(0) == 208)
        try check(AppSettings.clampedWidth(500) == 440)
        try check(AppSettings.clampedWidth(360, total: 720) == 280)
        try check(AppSettings.clampedWidth(440, total: 920) == 440)
        try check(AppSettings.clampedWidth(1000, total: 320) == 208)
        try check(AppSettings.clampedWidth(.nan) == 268)
    }

    static func avatars() throws {
        let bytes = SnapshotTests.bytes, number = SnapshotTests.number
        let base = "https://wework.qpic.cn/sample"
        for count in [0, 4, 9, 25] {
            var body = number(2, 7) + number(12, 1)
            body += bytes(15, bytes(18, Data("\(base)/group/0".utf8)))
            var contacts = Data()
            for i in 0..<count {
                let id = number(1, UInt64(i + 10))
                body += bytes(5, id)
                contacts = bytes(2, id + bytes(12, Data("\(base)/\(i)/0".utf8))) + contacts
            }
            let data = SnapshotTests.frame(bytes(1, body) + contacts)
            guard let chat = try ConvSnapshotParser.parse(data).first else { throw FailedCheck("Missing chat") }
            try check(chat.memberCount == count && chat.memberLabels.count == min(9, count))
            try check(chat.avatarURLs == (0..<min(9, count)).map { "\(base)/\($0)/0" })
            try check(chat.groupIconURL == "\(base)/group/0")
        }
        let legacy = Data(#"{"id":42,"name":"Demo","memberCount":3,"isPinned":true,"lastActiveAt":0}"#.utf8)
        let old = try JSONDecoder().decode(GroupChat.self, from: legacy)
        try check(old.avatarURLs.isEmpty && old.memberLabels.isEmpty)
    }

    static func malformed() throws {
        let bytes = SnapshotTests.bytes, number = SnapshotTests.number
        let raw = Data([0x80])
        var body = number(2, 4) + number(12, 1) + bytes(5, raw) + bytes(15, raw)
        body += bytes(5, number(1, 7)) + bytes(5, bytes(7, Data("https://p.qlogo.cn/a".utf8)))
        let invalid = number(1, 7) + bytes(12, Data("https://wework.qpic.cn.evil.invalid/a".utf8))
        let data = SnapshotTests.frame(bytes(1, body) + bytes(2, raw) + bytes(2, invalid))
        let groups = try ConvSnapshotParser.parse(data)
        try check(groups.first?.memberCount == 3 && groups.first?.groupIconURL == nil)
        try check(groups.first?.avatarURLs == ["https://p.qlogo.cn/a"])
    }

    static func geometry() throws {
        let patterns = [[1], [2], [1,2], [2,2], [2,3], [3,3], [1,3,3], [2,3,3], [3,3,3]]
        for count in 1...9 {
            let frames = AvatarGrid.frames(count: count)
            try check(frames.count == count)
            let rows = Dictionary(grouping: frames, by: \.minY)
            try check(rows.keys.sorted().map { rows[$0]?.count ?? 0 } == patterns[count - 1])
            for row in rows.values {
                try check(abs((row.first?.minX ?? 0) + (row.last?.maxX ?? 0) - 38) < 0.001)
            }
            for (index, rect) in frames.enumerated() {
                try check(CGRect(x: 1.5, y: 1.5, width: 35, height: 35).contains(rect))
                try check(frames.prefix(index).allSatisfy { !$0.intersects(rect) })
            }
        }
        try check(AvatarGrid.frames(count: 88).count == 9)
    }

    static func cache() throws {
        let fixture = try Fixture()
        guard let url = AvatarSource.validated("https://wework.qpic.cn/demo/0") else { throw FailedCheck("avatar") }
        let files = AvatarSource.cacheCandidates(for: url, in: fixture.root)
        let thumb = try fixture.write(fixture.root.appendingPathComponent("057e5cfb1e7bbc639e445c10d60aed31.jpg"), "demo")
        try check(files.first(where: \.isPlainFile) == thumb)
        let exact = try fixture.write(fixture.root.appendingPathComponent("73164c8bbbfa0adff7643444b568afca"), "demo")
        try check(files.first(where: \.isPlainFile) == exact)
        try check(files.contains { $0.lastPathComponent == "73164c8bbbfa0adff7643444b568afca.png" })
        try check(AvatarSource.downloads(url).map(\.lastPathComponent) == ["100", "0"])
        for bad in ["file:///tmp/demo", "http://p.qlogo.cn/a", "https://invalid.test/a", "https://p.qlogo.cn:8080/image",
                    "https://p.qlogo.cn@evil.test/a", "https://evil.test@p.qlogo.cn/a", "https://wework.qpic.cn.other/a"] {
            try check(AvatarSource.validated(bad) == nil)
        }
    }
}
