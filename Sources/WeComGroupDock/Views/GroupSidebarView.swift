import SwiftUI
import WeComGroupDockCore

struct GroupSidebarView: View {
    @Environment(\.chromeProfile) private var chrome
    @ObservedObject var dock: DockCoordinator
    @Binding var query: String
    @Binding var showHidden: Bool
    let avatars: (any AvatarProviding)?
    @State private var footerHovered = false

    private var visible: [GroupState] {
        dock.groups.filter { group in
            (showHidden || !group.prefs.hidden) && (query.isEmpty ||
                group.group.name.localizedCaseInsensitiveContains(query) ||
                group.files.contains { $0.name.localizedCaseInsensitiveContains(query) })
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("搜索", text: $query).textFieldStyle(.plain)
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                        .buttonStyle(.plain).help("清除")
                }
            }.padding(.horizontal, 11).frame(height: 31).glassCapsule()
                .padding(.horizontal, 13).padding(.top, chrome.sidebarTopPadding)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach([true, false], id: \.self) { pinned in
                        let items = visible.filter { $0.group.isPinned == pinned }
                        if !items.isEmpty {
                            Text(pinned ? "置顶" : "全部").font(Glass.meta.weight(.semibold))
                                .foregroundStyle(.tertiary).padding(.leading, 8).padding(.top, 5).padding(.bottom, 3)
                            ForEach(items) { group in
                                SidebarRow(item: group, avatars: avatars, selected: group.id == dock.selected) {
                                    dock.selectGroup(group.id)
                                }.contextMenu {
                                    Button(group.prefs.hidden ? "取消隐藏" : "隐藏群聊") {
                                        dock.edit(group.id) { $0.hidden.toggle() }
                                    }
                                }
                            }
                        }
                    }
                    if visible.isEmpty { Text("暂无匹配群聊").foregroundStyle(.secondary).padding(10) }
                }.padding(.horizontal, 8)
            }
            .padding(.bottom, 3)
            Button { showHidden.toggle() } label: {
                Label("已隐藏", systemImage: showHidden ? "eye" : "eye.slash")
                    .font(Glass.control).foregroundStyle(showHidden ? .primary : .secondary)
                    .padding(.horizontal, 10).frame(height: 27)
                    .background {
                        if showHidden || footerHovered { Color.clear.glassCapsule() }
                    }.contentShape(Glass.capsule)
            }.buttonStyle(.plain).onHover { footerHovered = $0 }
                .animation(Glass.hover, value: showHidden || footerHovered)
                .accessibilityAddTraits(showHidden ? .isSelected : [])
                .help(showHidden ? "不显示隐藏群聊" : "显示隐藏群聊")
                .padding(.leading, 8).padding(.bottom, 13)
        }
        .onChange(of: visible.map(\.id)) { _, ids in
            if !ids.contains(where: { $0 == dock.selected }) { dock.selectGroup(ids.first) }
        }
    }
}

private struct SidebarRow: View {
    @Environment(\.chromeProfile) private var chrome
    let item: GroupState
    let avatars: (any AvatarProviding)?
    @Environment(\.glassTheme) private var theme
    let selected: Bool
    let action: () -> Void
    @State private var hovered = false

    private var time: String {
        let date = item.group.lastActiveAt
        if Calendar.current.isDateInToday(date) { return "今天" }
        if Calendar.current.isDateInYesterday(date) { return "昨天" }
        return date.formatted(.dateTime.month(.twoDigits).day(.twoDigits).locale(Locale(identifier: "en_US")))
    }

    var body: some View {
        let name = item.group.name
        let count = item.pending.count
        Button(action: action) {
            HStack(spacing: 9) {
                WeComGroupAvatarView(group: item.group, store: avatars)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Text(name).font(.system(size: 13.5, weight: .medium)).truncationMode(.tail)
                        if item.group.isPinned {
                            Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Text(time).font(.system(size: 10.5)).foregroundStyle(.tertiary).monospacedDigit().fixedSize()
                    }
                    HStack(spacing: 4) {
                        if item.prefs.hidden { Image(systemName: "eye.slash").foregroundStyle(.secondary) }
                        if let folder = item.folder {
                            Image(systemName: "folder").font(.system(size: 10)).foregroundStyle(.secondary)
                            Text(folder.lastPathComponent + (item.files.isEmpty ? "" : " · \(item.files.count)文件"))
                                .foregroundStyle(.secondary)
                        } else if item.unavailable { Text("路径失效").foregroundStyle(.orange) }
                        else { Text("未设路径").foregroundStyle(.tertiary) }
                        Spacer(minLength: 0)
                        if count > 0 {
                            Text("\(count)").font(Glass.meta.bold()).monospacedDigit().foregroundStyle(.white)
                                .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 17)
                                .background(theme.accent, in: Glass.capsule).fixedSize()
                        }
                    }.font(.system(size: 11.5)).frame(height: 17)
                }.lineLimit(1)
            }.padding(.horizontal, 8).frame(height: 56).contentShape(Glass.curve(chrome.sidebarRowCornerRadius))
                .background(selected ? theme.accent.opacity(0.16) : Color.primary.opacity(hovered ? 0.065 : 0),
                            in: Glass.curve(chrome.sidebarRowCornerRadius))
        }.buttonStyle(.plain).onHover { hovered = $0 }.animation(Glass.hover, value: hovered)
            .help(name + " · " + (item.folder?.path ?? (item.unavailable ? "路径失效" : "未设保存路径")))
    }
}
