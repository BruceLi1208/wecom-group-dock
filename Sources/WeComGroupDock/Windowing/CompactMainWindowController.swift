import SwiftUI
import WeComGroupDockCore
import QuickLookUI

final class DockWindow: NSWindow {
    override func zoom(_ sender: Any?) {}
    override func toggleFullScreen(_ sender: Any?) {}
    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }
    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = QuickLookCoordinator.shared }
    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = nil }
}

final class CompactMainWindowController: NSWindowController, NSWindowDelegate {
    init(dock: DockCoordinator) {
        let window = DockWindow(contentRect: NSRect(x: 0, y: 0, width: 920, height: 580),
                                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                backing: .buffered, defer: false)
        super.init(window: window)
        window.title = "企微群文件"
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.collectionBehavior = [.fullScreenNone]
        window.standardWindowButton(.zoomButton)?.isEnabled = false
        window.isReleasedWhenClosed = false
        window.delegate = self
        let host = NSHostingView(rootView: MainSplitView(dock: dock, avatars: WeComAvatarStore()).ignoresSafeArea()
            .environment(\.locale, Locale(identifier: "zh_CN")))
        host.sizingOptions = []
        window.contentView = host
        window.minSize = NSSize(width: 720, height: 480)
        window.maxSize = NSSize(width: 1320, height: 820)
        window.center()
    }

    required init?(coder: NSCoder) { nil }

    func windowWillClose(_ notification: Notification) {
        WindowCoordinator.shared.mainClosed()
    }
}
