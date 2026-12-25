import SwiftUI
@testable import WeComGroupDockCore

// Render the application views in an offscreen host. The desktop and window chrome
// are synthetic. No real accounts, app stores, AX connections or screen capture.
@main @MainActor
enum Preview {
    static func sample(active: Bool, dark: Bool = false) -> DockCoordinator {
        let folder = URL(fileURLWithPath: "/Demo/春季课程资料")
        let samples = ["第六讲 · 导数与变化率.pptx", "微积分课堂练习 06.pptx", "函数的极限与连续性.pptx",
                       "第五讲 · 极限的运算.pptx", "章节回顾与答疑.pptx", "第一讲 · 课程导览.pptx",
                       "教学大纲.docx", "期中复习.doc", "例题精讲.pdf", "习题答案.pdf", "课程安排.xlsx"]
        let files = samples.enumerated().map { i, name -> GroupFileRecord in
            let cloud = i == 1 || i == 5
            let id = FileID(group: 5, md5: cloud ? "cloud:\(i)" : "mock-\(i)", name: name)
            let entry = CrawledFileEntry(filename: name, sizeText: ["2.8 MB", "842 KB", "1.6 MB", "3.4 MB"][i % 4],
                                         timeText: ["今天 14:32", "今天 09:16", "昨天 17:40", "昨天 11:28", "周二 10:25", "周一 13:00"][min(i, 5)],
                                         sender: ["林老师", "陈一", "方老师"][i % 3], isWeDrive: i == 1)
            let binding = BindingRecord(id: id, size: 125, timestamp: .now, source: .autoCrawl, entry: entry)
            let local = HistoricalCacheFile(url: folder.appendingPathComponent(name), md5: id.md5, size: 125, date: .now, month: "")
            let status: SyncStatus = i == 3 ? .saved([local.url]) : cloud ? .unsavedCloud(conflict: false) : .unsaved(conflict: i == 4)
            return GroupFileRecord(binding: binding, cache: cloud ? nil : local, status: status)
        }
        var snapshot = Snapshot()
        snapshot.settings.themePreset = dark ? .violet : .ocean
        snapshot.settings.appearance = dark ? .dark : .light
        snapshot.settings.sidebarWidth = 288
        snapshot.profiles = ["教学账号", "个人账号"]
        snapshot.profile = "教学账号"
        snapshot.groups = ["高等数学研讨班", "大学物理实验室", "英语读书会", "学术交流中心", "计算机科学与技术", "建筑与设计", "摄影工作坊", "创新项目组"].enumerated().map { i, name in
            var group = GroupChat(id: UInt64(5 + i), name: name, memberCount: [32, 4, 6, 8, 9, 4, 7, 5][i], isPinned: i < 3, lastActiveAt: Calendar.current.date(byAdding: .day, value: -i / 2, to: .now) ?? .now)
            if [0, 1, 3, 5].contains(i) {
                group.avatarURLs = (0..<min(9, group.memberCount)).map { String(i * 11 + $0) }
            }
            let count = [files.count, 2, 0, 3, 0, 1, 0, 0][i]
            return GroupState(group: group, prefs: GroupPreferences(), folder: i == 2 || i == 4 ? nil : URL(fileURLWithPath: "/Demo/" + ["春季课程资料", "物理实验", "", "学术交流", "", "设计参考", "作品集", "项目资料"][i]), recursive: true,
                              files: Array(files.prefix(count)), crawlState: GroupCrawlState(lastCrawledAt: .now.addingTimeInterval(-310), fileCount: 11, source: .autoCrawl))
        }
        let progress = OperationProgress(kind: .crawlGroup, title: "抓取中", detail: "已发现 14", fraction: 0.62)
        return DockCoordinator(preview: snapshot, selected: 5, progress: active ? progress : nil, checked: Set(files.prefix(3).map(\.id)))
    }

    static func main() throws {
        _ = NSApplication.shared
        for dark in [false, true] {
            let dock = sample(active: true, dark: dark)
            let main = MainSplitView(dock: dock, avatars: DemoAvatars(), initialCategories: [.ppt])
                .frame(width: 920, height: 580)
                .background(Desktop().frame(width: 1020, height: 670).blur(radius: 28))
                .clipShape(Glass.curve(14)).rim(Glass.curve(14))
                .overlay(alignment: .topLeading) {
                    HStack(spacing: 8) {
                        ForEach([Color.red, .yellow, .gray], id: \.self) { color in
                            Circle().fill(color).frame(width: 12, height: 12)
                        }
                    }.padding(.leading, 14).padding(.top, 10)
                }
            try render(main, name: dark ? "main_dark" : "main_light", dark: dark, width: 1020, height: 670)
        }
        let darkDock = sample(active: true, dark: true)
        try render(SettingsPopoverView(dock: darkDock).fixedSize().clipShape(Glass.curve(20)).rim(Glass.curve(20)),
                   name: "settings_dark", dark: true, width: 448, height: 578)
        try render(FloatingHUDView(dock: darkDock, collapsed: false).frame(width: 360, height: 500),
                   name: "hud_expanded_dark", dark: true, width: 476, height: 604)
        let pair = HStack(spacing: 22) {
            FloatingHUDView(dock: sample(active: false), collapsed: true).frame(width: 158, height: 38)
            FloatingHUDView(dock: sample(active: true), collapsed: true).frame(width: 158, height: 38)
        }
        try render(pair, name: "hud_collapsed_light", dark: false, width: 440, height: 148)
    }

    static func render<V: View>(_ view: V, name: String, dark: Bool, width: CGFloat, height: CGFloat) throws {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        NSApp.appearance = appearance
        let root = ZStack {
            Desktop()
            view.shadow(color: .black.opacity(0.24), radius: 17, y: 10)
        }.frame(width: width, height: height).clipped()
            .environment(\.colorScheme, dark ? .dark : .light)
            .environment(\.locale, Locale(identifier: "zh_CN"))
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: width, height: height),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = appearance
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: root)
        host.sizingOptions = []
        window.contentView = host
        window.orderBack(nil)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.3))
        // cacheDisplay has no WindowServer backdrop. Blend the native fallback fills
        // with the synthetic desktop so its hues still show through the glass.
        func blendBackdrop(_ view: NSView) {
            if let effect = view as? NSVisualEffectView, effect.blendingMode == .behindWindow {
                effect.alphaValue = dark ? 0.70 : 0.58
            }
            view.subviews.forEach(blendBackdrop)
        }
        blendBackdrop(host)
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * 2), pixelsHigh: Int(height * 2),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { throw CocoaError(.fileWriteUnknown) }
        rep.size = host.bounds.size
        host.cacheDisplay(in: host.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        let path = URL(fileURLWithPath: ".build/ui-preview/\(name).png")
        try png.write(to: path)
        print(path.path)
        window.close()
    }
}

// Isolated in-memory thumbnails to exercise image cropping and missing member tiles.
private struct DemoAvatars: AvatarProviding {
    func image(_ address: String) async -> CGImage? {
        guard let n = Int(address), n % 4 != 1,
              let c = CGContext(data: nil, width: 80, height: 80, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        func fill(_ hex: String) {
            let color = HexColor(hex)
            c.setFillColor(red: color.red, green: color.green, blue: color.blue, alpha: 1)
        }
        func oval(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
            c.fillEllipse(in: CGRect(x: x, y: y, width: w, height: h))
        }
        fill(["FFB484", "83C5BE", "9BD3FA", "FFE2AF", "ADC8B5"][n % 5])
        c.fill(CGRect(x: 0, y: 0, width: 80, height: 80))
        if n % 3 == 0 {
            fill("FFF3D4")
            oval(44, 47, 19, 19)
            fill(n % 2 == 0 ? "748DB9" : "427B77")
            oval(-18, -27, 108, 68)
            fill("254761")
            oval(15, -17, 87, 45)
        } else {
            fill(n % 2 == 0 ? "2D2736" : "6C473B")
            oval(17, n % 2 == 0 ? 11 : 28, 46, n % 2 == 0 ? 62 : 43)
            fill(["FFFBE8", "2C596C", "BF5D42", "4E5275"][n % 4])
            oval(6, -30, 68, 59)
            fill(n % 3 == 1 ? "FFCCA2" : "D89876")
            oval(23, 24, 34, 40)
            fill(n % 2 == 0 ? "2D2736" : "6C473B")
            oval(20, 52, 31, 17)
            oval(45, 51, 14, 14)
            oval(31, 41, 3, 4)
            oval(46, 41, 3, 4)
        }
        return c.makeImage()
    }
}

private struct Desktop: View {
    @Environment(\.colorScheme) var scheme
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            ZStack {
                LinearGradient(colors: [Color(red: 0.18, green: 0.47, blue: 0.81), Color(red: 0.69, green: 0.88, blue: 1),
                                         Color(red: 1, green: 0.76, blue: 0.58)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Ellipse().fill(LinearGradient(colors: [.white.opacity(0.7), .cyan, .blue], startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 1.8, height: h * 1.9).rotationEffect(.degrees(-27)).position(x: w * 0.92, y: h * 1.24)
                Ellipse().fill(LinearGradient(colors: [.indigo.opacity(0.68), .blue, .teal], startPoint: .topLeading, endPoint: .bottom))
                    .frame(width: w * 1.4, height: h * 1.6).rotationEffect(.degrees(25)).position(x: w * 0.14, y: h * 1.4)
                Ellipse().fill(LinearGradient(colors: [Color.white.opacity(0.5), .cyan.opacity(0.1), .clear], startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 1.4, height: h * 0.95).rotationEffect(.degrees(-35)).position(x: w * 0.58, y: h * 0.82)
                    .blur(radius: h * 0.025)
            }.blur(radius: 5).overlay(Color.black.opacity(scheme == .dark ? 0.50 : 0))
        }
    }
}
