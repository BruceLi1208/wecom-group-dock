import SwiftUI
import WeComGroupDockCore

struct FloatingHUDView: View {
    @Environment(\.chromeProfile) private var chrome
    @ObservedObject var dock: DockCoordinator
    let collapsed: Bool
    @State private var expandedSaved = false
    @State private var focused: FileID?
    private var windows: WindowCoordinator { .shared }
    private var following: Bool { dock.settings.follow && dock.settings.accessibility }
    private var current: GroupState? {
        if following, let active = dock.group(dock.activeWeComGroupId), !active.prefs.hidden { return active }
        return dock.group(dock.selected).flatMap { $0.prefs.hidden ? nil : $0 } ?? dock.groups.first { !$0.prefs.hidden }
    }
    @State private var categories = Set<FileCategory>()
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var countLabel: String {
        if dock.total > 0 { return "\(dock.total) 未存" }
        if dock.issue != nil || dock.groups.contains(where: \.unavailable) { return "请检查路径" }
        if !dock.groups.contains(where: { $0.folder != nil }) { return "待设路径" }
        return "全部已存"
    }

    var body: some View { content.glassStyle(dock.settings) }

    @ViewBuilder private var content: some View {
        if collapsed {
            HStack(spacing: 9) {
                if let progress = dock.operationProgress {
                    ProgressRing(progress: progress)
                    Text(progress.kind == .save ? "保存" : "抓取")
                    Text(progress.percentage)
                } else {
                    Image(systemName: "tray.and.arrow.down.fill").foregroundStyle(.tint)
                    Text(countLabel)
                }
            }.font(Glass.label).monospacedDigit().frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(GlassBackdrop()).clipShape(Glass.capsule).rim(Glass.capsule)
                .overlay(DragSurface { windows.hud.toggle() }).help("展开浮窗")
        } else {
            VStack(spacing: 9) {
                topBar
                NotificationView(dock: dock)
                if let group = current { files(group) }
                else {
                    ContentUnavailableView("暂无可用群聊", systemImage: "person.2")
                    Button("打开主窗口") { windows.showMain() }.buttonStyle(GlassButton())
                }
            }.padding(13).frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(GlassBackdrop()).clipShape(Glass.curve(22)).rim(Glass.curve(22))
                .animation(reduce ? nil : Glass.spring, value: dock.operationProgress != nil)
                .onChange(of: current?.id) { _, _ in
                    categories.removeAll()
                    focused = nil
                    expandedSaved = false
                }
        }
    }

    private var topBar: some View {
        HStack(spacing: 6) {
            Menu {
                Toggle("自动跟随当前群", isOn: Binding(get: { following }, set: { value in
                    dock.configure { $0.follow = value }
                })).disabled(!dock.settings.accessibility)
                Divider()
                ForEach(dock.groups.filter { !$0.prefs.hidden }) { group in
                    Button("\(group.group.name)  ·  \(group.pending.count)") {
                        if following { dock.configure { $0.follow = false } }
                        dock.selectGroup(group.id)
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    if following { Image(systemName: "location.fill").foregroundStyle(.tint).help("跟随企微") }
                    Text(current?.group.name ?? "选择群聊").font(Glass.label).lineLimit(1)
                }
            }.menuStyle(.borderlessButton).tint(.primary).padding(.horizontal, 10).frame(height: 30).glassCapsule()
            Glass.capsule.fill(.tertiary).frame(width: 24, height: 4)
                .frame(width: 35, height: 26).overlay(DragSurface())
            IconButton("展开主窗口", "arrow.up.left.and.arrow.down.right") {
                dock.selectGroup(current?.id)
                windows.showMain()
            }
            IconButton("收起为胶囊", "minus") { windows.hud.toggle() }
            IconButton("关闭", "xmark") { windows.toggleHUD() }
        }
    }

    @ViewBuilder private func files(_ group: GroupState) -> some View {
        let filtered = FileCategory.filter(group.files, query: "", status: .all, categories: categories)
        let saved = filtered.filter { $0.status.matchedURL != nil }
        let pending = filtered.filter(\.status.selectable)
        HStack(spacing: 6) {
            Button {
                if let folder = group.folder { NSWorkspace.shared.open(folder) } else { dock.chooseFolder(group) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "folder.fill").foregroundStyle(.blue)
                    Text(group.folder?.lastPathComponent ?? (group.unavailable ? "路径失效" : "选择文件夹"))
                        .lineLimit(1).truncationMode(.middle)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.plain).font(Glass.control).help(group.folder?.path ?? "设置保存路径")
            if group.folder != nil {
                Button("更改") { dock.chooseFolder(group) }.buttonStyle(GlassButton(size: 24)).help("更改保存路径")
            }
            IconButton("重新抓取本群", "arrow.clockwise", size: 24) { dock.crawlGroup(group.id) }
                .disabled(dock.saving || dock.crawling == group.id)
        }.padding(.leading, 10).padding(.trailing, 6).frame(height: 36).glassCard(chrome.cardCornerRadius)
        if let progress = dock.operationProgress {
            GlassProgressBarView(progress: progress, stop: dock.stop)
        }
        if !group.files.isEmpty {
            FileFilterStrip(files: group.files, selected: $categories, compact: true)
        }
        ScrollView {
            LazyVStack(spacing: 2) {
                ForEach(pending) { item in
                    FileRowView(dock: dock, item: item, focused: $focused, compact: true)
                }
                if group.files.isEmpty {
                    VStack(spacing: 10) {
                        Text("暂无群文件").foregroundStyle(.secondary)
                        if dock.permission.trusted {
                            Button("抓取本群") { dock.crawlGroup(group.id) }.disabled(dock.crawling != nil || dock.saving)
                        } else { Button("去授权") { dock.requestPermission() } }
                    }.buttonStyle(GlassButton()).padding(.top, 45)
                }
                if !saved.isEmpty {
                    DisclosureGroup("已保存 (\(saved.count))", isExpanded: $expandedSaved) {
                        ForEach(saved) { item in
                            FileRowView(dock: dock, item: item, focused: $focused, compact: true)
                        }
                    }.padding(.top, 6).font(Glass.control)
                }
            }.padding(.bottom, 54)
        }.id(group.id).frame(maxHeight: .infinity)
            .overlay(alignment: .bottom) {
                HStack(spacing: 7) {
                    let checked = dock.checked(group)
                    SelectAllButton(dock: dock, candidates: pending, compact: true)
                    if !checked.isEmpty {
                        IconButton("清空选择", "xmark", size: 20) {
                            dock.selection.subtract(checked.map(\.id))
                        }.disabled(dock.saving)
                    }
                    Spacer(minLength: 0)
                    Button("另存为") { dock.saveAs(group) }.buttonStyle(GlassButton())
                        .disabled(dock.busy || dock.saving || checked.isEmpty)
                    Button("保存 (\(checked.count))") { dock.save(group) }.buttonStyle(GlassButton(primary: true))
                        .disabled(dock.busy || dock.saving || checked.isEmpty)
                }.padding(8).glassCard(chrome.floatingDockCornerRadius, floating: true)
            }
    }
}

private struct DragSurface: NSViewRepresentable {
    var click: (() -> Void)? = nil
    final class Handle: NSView {
        var click: (() -> Void)?
        private var start = NSPoint.zero
        private var origin = NSPoint.zero
        private var dragged = false
        override var mouseDownCanMoveWindow: Bool { false }
        override func mouseDown(with event: NSEvent) {
            start = NSEvent.mouseLocation
            origin = window?.frame.origin ?? .zero
            dragged = false
        }
        override func mouseDragged(with event: NSEvent) {
            let point = NSEvent.mouseLocation
            if hypot(point.x - start.x, point.y - start.y) > 3 { dragged = true }
            if dragged { window?.setFrameOrigin(NSPoint(x: origin.x + point.x - start.x, y: origin.y + point.y - start.y)) }
        }
        override func mouseUp(with event: NSEvent) { if !dragged { click?() } }
    }
    func makeNSView(context: Context) -> Handle { Handle() }
    func updateNSView(_ view: Handle, context: Context) { view.click = click }
}
