import SwiftUI
import WeComGroupDockCore

struct DestinationCardView: View {
    @Environment(\.chromeProfile) private var chrome
    @ObservedObject var dock: DockCoordinator
    let group: GroupState

    var body: some View {
        HStack(spacing: 8) {
            if let folder = group.folder {
                Image(systemName: "folder.fill").foregroundStyle(.blue).font(.system(size: 16))
                Button(folder.lastPathComponent) { NSWorkspace.shared.open(folder) }
                    .buttonStyle(.plain).font(Glass.label).lineLimit(1).truncationMode(.middle).help(folder.path)
                Menu {
                    Button("跟随全局设置") { dock.edit(group.id) { $0.recursive = nil } }
                    Button("包含子文件夹") { dock.edit(group.id) { $0.recursive = true } }
                    Button("仅当前文件夹") { dock.edit(group.id) { $0.recursive = false } }
                } label: {
                    Text(group.recursive ? "含子目录" : "仅当前")
                }.menuStyle(.borderlessButton).tint(.primary).fixedSize().font(Glass.meta).foregroundStyle(.secondary)
                    .padding(.horizontal, 7).frame(height: 22).glassCapsule()
                Spacer(minLength: 0)
                Button("更改") { dock.chooseFolder(group) }.buttonStyle(GlassButton(size: 25))
                IconButton("在 Finder 中打开", "arrow.up.forward", size: 25) { NSWorkspace.shared.open(folder) }
            } else {
                Label(group.unavailable ? "路径失效" : "未设保存路径",
                      systemImage: group.unavailable ? "exclamationmark.triangle.fill" : "folder.badge.plus")
                    .font(Glass.label).foregroundStyle(group.unavailable ? Color.orange : .secondary)
                Spacer()
                Button("选择文件夹") { dock.chooseFolder(group) }.buttonStyle(GlassButton(primary: true))
            }
        }.padding(.leading, 12).padding(.trailing, 9).frame(height: 42).glassCard(chrome.cardCornerRadius)
    }
}
