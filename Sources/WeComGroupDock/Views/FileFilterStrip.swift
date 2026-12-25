import SwiftUI
import WeComGroupDockCore

struct FileFilterStrip: View {
    @Environment(\.glassTheme) private var theme
    let files: [GroupFileRecord]
    @Binding var selected: Set<FileCategory>
    var compact = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let counts = Dictionary(uniqueKeysWithValues: FileCategory.availableCategories(in: files).map { ($0.category, $0.count) })
        ScrollView(.horizontal) {
            HStack(spacing: compact ? 5 : 6) {
                pill(nil, files.count) { selected.removeAll() }
                ForEach(FileCategory.allCases.filter { counts[$0] != nil || selected.contains($0) }) { category in
                    pill(category, counts[category] ?? 0) {
                        selected = category.toggling(in: selected, available: Set(counts.keys))
                    }
                }
            }.animation(reduce ? nil : Glass.spring, value: selected)
        }.scrollIndicators(.hidden).frame(height: compact ? 25 : 27)
    }

    private func pill(_ category: FileCategory?, _ count: Int, action: @escaping () -> Void) -> some View {
        let active = category.map(selected.contains) ?? selected.isEmpty
        let dark = scheme == .dark
        let pillTint = category?.tint ?? theme.accent
        // Darken bright system tints against light glass, retaining their hue.
        let activeText = dark ? Color.white : Color(nsColor: NSColor(pillTint).blended(withFraction: 0.40, of: .black) ?? NSColor(pillTint))
        return Button(action: action) {
            HStack(spacing: 4) {
                if let category {
                    Circle().fill(category.tint).frame(width: 6, height: 6)
                }
                Text(category?.title ?? "全部").font(.system(size: compact ? 11 : 12, weight: .medium))
                Text("\(count)").font(Glass.meta).monospacedDigit()
                    .foregroundStyle(active ? activeText.opacity(0.78) : Color.secondary)
            }.padding(.horizontal, compact ? 8 : 10).frame(height: compact ? 24 : 26)
                .foregroundStyle(active ? activeText : Color.primary)
                .background(pillTint.opacity(active ? (dark ? 0.26 : 0.15) : 0), in: Glass.capsule)
                .interactiveHover().glassCapsule()
                .overlay {
                    Glass.capsule.strokeBorder(pillTint.opacity(active ? (dark ? 0.60 : 0.42) : 0), lineWidth: 1)
                        .clipShape(Glass.capsule)
                }
                .contentShape(Glass.capsule)
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
    }
}

struct StatusPicker: View {
    @Binding var value: FileStatusFilter
    @Namespace private var indicator
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        HStack(spacing: 0) {
            ForEach(FileStatusFilter.allCases, id: \.self) { filter in
                Button { value = filter } label: {
                    Text(filter == .all ? "全部" : filter == .saved ? "已保存" : "未保存")
                        .font(Glass.control).frame(width: 61, height: 24)
                        .foregroundStyle(value == filter ? .primary : .secondary)
                        .background {
                            if value == filter {
                                Glass.capsule.fill(Color(nsColor: .controlBackgroundColor).opacity(0.82))
                                    .glassCapsule(floating: true).matchedGeometryEffect(id: "thumb", in: indicator)
                            }
                        }.contentShape(Glass.capsule)
                }.buttonStyle(.plain).accessibilityAddTraits(value == filter ? .isSelected : [])
            }
        }.padding(2).background(Color.primary.opacity(0.06), in: Glass.capsule).rim(Glass.capsule)
            .animation(reduce ? nil : Glass.spring, value: value)
    }
}

struct SelectAllButton: View {
    @ObservedObject var dock: DockCoordinator
    let candidates: [GroupFileRecord]
    var compact = false
    var body: some View {
        let all = !candidates.isEmpty && candidates.allSatisfy { dock.selection.contains($0.id) }
        Button(all ? "取消全选" : compact ? "全选" : "全选 \(candidates.count)") {
            dock.toggleAll(candidates)
        }.buttonStyle(GlassButton()).disabled(candidates.isEmpty || dock.saving)
            .help("仅选择当前筛选结果中的未保存文件")
    }
}
