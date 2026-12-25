import SwiftUI
import WeComGroupDockCore
import UniformTypeIdentifiers

struct FileRowView: View {
    @Environment(\.glassTheme) private var theme
    @ObservedObject var dock: DockCoordinator
    let item: GroupFileRecord
    @Binding var focused: FileID?
    var compact = false
    @FocusState private var keyboard: Bool

    private var icon: NSImage {
        NSWorkspace.shared.icon(for: UTType(filenameExtension: (item.name as NSString).pathExtension) ?? .data)
    }

    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    private var selected: Bool { dock.selection.contains(item.id) }

    private var metadata: String {
        let size = item.sizeText.flatMap { $0.isEmpty ? nil : $0 } ??
            (item.size > 0 || item.cache != nil ? ByteCountFormatter.string(fromByteCount: item.size, countStyle: .file) : "")
        let time = item.timeText.flatMap { $0.isEmpty ? nil : $0 } ??
            (item.source == .snapshot ? item.date.formatted(.relative(presentation: .numeric).locale(Locale(identifier: "zh_CN"))) : "")
        return [size, time, compact ? "" : item.sender ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: compact ? 6 : 10) {
            if item.status.selectable {
                Button {
                    if selected { dock.selection.remove(item.id) } else { dock.selection.insert(item.id) }
                    focused = item.id
                    keyboard = true
                } label: {
                    ZStack {
                        Circle().strokeBorder(Color.secondary.opacity(0.55), lineWidth: 1.2)
                        if selected {
                            Circle().fill(theme.accent)
                            Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }.frame(width: 17, height: 17).contentShape(Circle())
                }.buttonStyle(.plain).accessibilityLabel(selected ? "取消选择" : "选择文件")
                    .accessibilityAddTraits(selected ? .isSelected : []).disabled(dock.saving)
                    .animation(reduce ? nil : Glass.spring, value: selected)
            } else {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.system(size: 17))
                    .frame(width: 17).accessibilityLabel("已保存")
            }
            Image(nsImage: icon).resizable().frame(width: compact ? 23 : 28, height: compact ? 23 : 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name).font(compact ? Glass.control : Glass.label).lineLimit(1)
                    .truncationMode(.middle).help(item.name)
                HStack(spacing: 5) {
                    Text(metadata).lineLimit(1).truncationMode(.tail).help(metadata)
                    if item.isWeDrive {
                        Text("微盘").padding(.horizontal, 4).background(Color.primary.opacity(0.07), in: Glass.capsule)
                    }
                }.font(Glass.meta).monospacedDigit().foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading)
            status.fixedSize()
            HStack(spacing: 3) {
                if let path = item.status.matchedURL {
                    IconButton("在 Finder 中显示已保存文件", "folder", size: 22) { reveal(path) }
                }
                if let url = item.cache?.url {
                    IconButton("QuickLook 预览", "eye", size: 22) { QuickLookCoordinator.shared.show(url) }
                }
            }.opacity(hovered || keyboard ? 1 : 0.4)
                .frame(width: compact ? nil : 47, alignment: .trailing)
        }
        .padding(.horizontal, compact ? 5 : 10).frame(height: 48)
        .background(focused == item.id ? theme.accent.opacity(0.1) :
                        Color.primary.opacity(hovered ? 0.055 : 0), in: Glass.curve(11))
        .onHover { hovered = $0 }.animation(Glass.hover, value: hovered)
        .contentShape(Rectangle()).focusable().focusEffectDisabled().focused($keyboard)
        .onChange(of: keyboard) { _, on in if on { focused = item.id } }
        .onKeyPress(.space) {
            guard let url = item.cache?.url else { return .ignored }
            QuickLookCoordinator.shared.show(url)
            return .handled
        }
        .onTapGesture(count: 2) {
            if let url = item.cache?.url { NSWorkspace.shared.open(url) }
        }
        .onTapGesture { focused = item.id; keyboard = true }
        .contextMenu {
            if let url = item.cache?.url {
                Button("在 Finder 中显示原缓存") { reveal(url) }
                Button("QuickLook 预览") { QuickLookCoordinator.shared.show(url) }
            }
            if let saved = item.status.matchedURL {
                Button("在 Finder 中显示已保存文件") { reveal(saved) }
            }
            Divider()
            if let group = dock.group(item.id.group) {
                Button("另存为…") { dock.saveAs(group, single: item) }.disabled(dock.saving || dock.busy)
            }
        }
    }

    private func reveal(_ url: URL) { NSWorkspace.shared.activateFileViewerSelecting([url]) }

    private var status: some View {
        Group {
            switch item.status {
            case .saved: Text("已存").foregroundStyle(.green)
            case .unsavedCloud(true), .unsaved(true): Text("同名冲突").foregroundStyle(.orange)
            case .unsavedCloud(false):
                Label("云端", systemImage: "icloud").foregroundStyle(.secondary).help("勾选保存时自动下载")
            case .needsFolder: Text("待设路径").foregroundStyle(.secondary)
            case .unavailable: Text("路径失效").foregroundStyle(.orange)
            case .unsaved(false):
                HStack(spacing: 4) {
                    Circle().fill(.orange).frame(width: 5, height: 5)
                    Text("未存").foregroundStyle(.secondary)
                }
            }
        }.font(Glass.meta.weight(.medium)).padding(.horizontal, 7).frame(height: 21)
            .background(Color.primary.opacity(0.045), in: Glass.capsule)
    }
}
