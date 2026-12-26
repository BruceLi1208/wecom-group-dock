import SwiftUI
import WeComGroupDockCore

struct GroupDetailView: View {
    @Environment(\.chromeProfile) private var chrome
    @ObservedObject var dock: DockCoordinator
    let group: GroupState
    let query: String
    @State var selectedCategories: Set<FileCategory> = []
    @State private var filter: FileStatusFilter = .all
    @State private var focused: FileID?
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let scoped = FileCategory.filter(group.files, query: query, status: filter, categories: [])
        let filtered = FileCategory.filter(scoped, query: "", status: .all, categories: selectedCategories)
        let checked = dock.checked(group)
        VStack(spacing: 0) {
            VStack(spacing: 9) {
                header
                DestinationCardView(dock: dock, group: group)
                if let progress = dock.operationProgress, dock.operationGroupID == group.id || progress.kind == .save {
                    GlassProgressBarView(progress: progress, stop: dock.stop)
                }
                HStack {
                    StatusPicker(value: $filter)
                    Spacer()
                    SelectAllButton(dock: dock, candidates: filtered.filter(\.status.selectable))
                }
                if !group.files.isEmpty {
                    FileFilterStrip(files: scoped, selected: $selectedCategories)
                }
            }.padding(.horizontal, 16).padding(.vertical, 8)
            ScrollView {
                LazyVStack(spacing: 2) {
                    if filtered.isEmpty {
                        Label(group.files.isEmpty ? "暂无群文件" : "暂无匹配文件", systemImage: "doc.text.magnifyingglass")
                            .foregroundStyle(.secondary).padding(.top, 25)
                    }
                    ForEach(filtered) { item in
                        FileRowView(dock: dock, item: item, focused: $focused)
                    }
                }.padding(.horizontal, 10).padding(.bottom, checked.isEmpty ? 12 : 78)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottom) {
                    if !checked.isEmpty {
                        actionDock(checked).padding(.horizontal, 16).padding(.bottom, 14)
                            .transition(reduce ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(reduce ? nil : Glass.spring, value: checked.isEmpty)
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(group.group.name).font(.system(size: 18, weight: .semibold)).lineLimit(1).help(group.group.name)
            Text("\(group.group.memberCount)人").font(.callout).foregroundStyle(.secondary).fixedSize()
            Spacer(minLength: 0)
            TimelineView(.periodic(from: .now, by: 30)) { context in
                Text(relativeTime(context.date)).font(Glass.meta).foregroundStyle(.secondary)
                    .padding(.horizontal, 8).frame(height: 21)
                    .background(Color.primary.opacity(0.05), in: Glass.capsule)
            }.fixedSize().help("上次抓取时间")
            if dock.crawling == group.id {
                Text("抓取中").font(Glass.control).foregroundStyle(.secondary)
                    .padding(.horizontal, 11).frame(height: 27).glassCapsule().opacity(0.78)
            } else {
                Button(group.crawlState == nil ? "抓取" : "重新抓取", systemImage: "arrow.clockwise") {
                    dock.crawlGroup(group.id)
                }.buttonStyle(GlassButton()).disabled(dock.saving)
            }
        }
    }

    private func relativeTime(_ now: Date) -> String {
        guard let date = group.crawlState?.lastCrawledAt else { return "未抓取" }
        let minutes = Int(now.timeIntervalSince(date) / 60)
        if minutes < 1 { return "刚刚" }
        if minutes < 60 { return "\(minutes)分钟前" }
        if minutes < 1440 { return "\(minutes / 60)小时前" }
        return "\(minutes / 1440)天前"
    }

    private func actionDock(_ checked: [GroupFileRecord]) -> some View {
        let cloud = checked.filter { $0.cache == nil }.count
        return HStack(spacing: 9) {
            Text("已选 \(checked.count)").font(Glass.label).monospacedDigit()
            if cloud > 0 {
                Label("\(cloud)", systemImage: "icloud").font(Glass.meta).monospacedDigit()
                    .foregroundStyle(.secondary).padding(.horizontal, 7).frame(height: 21).glassCapsule()
            }
            IconButton("清空选择", "xmark", size: 21) {
                dock.selection.subtract(checked.map(\.id))
            }.disabled(dock.saving)
            Spacer(minLength: 0)
            Button("另存为") { dock.saveAs(group) }.buttonStyle(GlassButton(size: 31))
                .disabled(dock.busy || dock.saving)
            Button("保存", systemImage: "arrow.down.to.line") { dock.save(group) }
                .buttonStyle(GlassButton(primary: true, size: 31)).disabled(dock.busy || dock.saving)
                .help("保存到默认路径")
        }.padding(.leading, 15).padding(.trailing, 10).padding(.vertical, 9)
            .glassCard(chrome.floatingDockCornerRadius, floating: true)
    }
}
