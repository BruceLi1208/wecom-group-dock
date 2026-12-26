import SwiftUI
import WeComGroupDockCore

struct MainSplitView: View {
    @Environment(\.chromeProfile) private var chrome
    @ObservedObject var dock: DockCoordinator
    var avatars: (any AvatarProviding)?
    var initialCategories: Set<FileCategory> = []
    @ObservedObject private var windows = WindowCoordinator.shared
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var query = ""
    @State private var showHidden = false

    @State private var liveSidebarWidth: Double?

    var body: some View {
        GeometryReader { geometry in
            let width = AppSettings.clampedWidth(liveSidebarWidth ?? dock.settings.sidebarWidth, total: geometry.size.width)
            panes(width: width)
                .overlay(alignment: .leading) {
                    SidebarSplitHandle(width: width, total: geometry.size.width, live: $liveSidebarWidth) { value in
                        dock.style { $0.sidebarWidth = value }
                    }.offset(x: width - 4)
                }
        }.background(GlassBackdrop()).glassStyle(dock.settings)
    }

    private func panes(width: Double) -> some View {
        let dark = scheme == .dark
        let detail = dock.group(dock.selected).flatMap { showHidden || !$0.prefs.hidden ? $0 : nil }
        return HStack(spacing: 0) {
            GroupSidebarView(dock: dock, query: $query, showHidden: $showHidden, avatars: avatars)
                .frame(width: width).background(Color.white.opacity(dark ? 0.035 : 0.22))
            VStack(spacing: 0) {
                toolbar
                VStack(spacing: 7) {
                    if !dock.permission.trusted {
                        HStack {
                            Image(systemName: "lock.shield.fill").foregroundStyle(.tint)
                            Text("需开启辅助功能以自动抓取").font(Glass.control)
                            Spacer()
                            Button("去授权") { dock.requestPermission() }.buttonStyle(GlassButton(primary: true, size: 23))
                        }.padding(.leading, 11).padding(5).glassCapsule()
                    }
                    NotificationView(dock: dock)
                    if let progress = dock.operationProgress,
                       detail == nil || (progress.kind != .save && detail?.id != dock.operationGroupID) {
                        GlassProgressBarView(progress: progress, stop: dock.stop)
                    }
                }.padding(.horizontal, 16)
                if let group = detail {
                    GroupDetailView(dock: dock, group: group,
                                    query: group.group.name.localizedCaseInsensitiveContains(query) ? "" : query,
                                    selectedCategories: initialCategories)
                        .id("\(dock.profile)/\(group.id)")
                } else {
                    ContentUnavailableView(dock.busy ? "正在读取群聊" : "选择企微群聊", systemImage: "person.2")
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .animation(reduce ? nil : Glass.spring, value: dock.operationProgress != nil)
        }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            Button("置顶群", systemImage: "arrow.triangle.2.circlepath") { dock.crawlAllPinned() }
                .buttonStyle(GlassButton(size: 29)).disabled(dock.crawling != nil || dock.saving)
                .help("抓取全部置顶群")
            IconButton("切换浮窗", "pip.exit") { windows.switchToHUD() }
            IconButton("刷新", "arrow.clockwise") { dock.refresh() }.disabled(dock.busy)
            IconButton("设置", "gearshape") { windows.settingsOpen.toggle() }
                .popover(isPresented: $windows.settingsOpen) { SettingsPopoverView(dock: dock) }
        }.padding(.horizontal, 16).frame(height: chrome.rightToolbarHeight)
    }
}
