import SwiftUI
import WeComGroupDockCore
import QuickLookUI

final class DockWindow: NSWindow, NSToolbarDelegate {
    convenience init(chrome: MacOSChromeProfile) {
        self.init(contentRect: NSRect(origin: .zero, size: WindowZoomTarget.compact),
                  styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                  backing: .buffered, defer: false)
        title = "企微群文件"
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        collectionBehavior = [.fullScreenNone]
        isReleasedWhenClosed = false
        minSize = NSSize(width: 720, height: 480)
        maxSize = NSSize(width: 1320, height: 820)
        if chrome.useUnifiedToolbar {
            let unified = NSToolbar(identifier: "WeComGroupDockUnifiedChrome")
            unified.delegate = self
            unified.showsBaselineSeparator = false
            unified.displayMode = .iconOnly
            toolbar = unified
            toolbarStyle = .unified
            titlebarSeparatorStyle = .none
        } else {
            toolbar = nil
        }
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { [] }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { [] }

    var liveTitlebarHeight: CGFloat {
        contentView?.superview?.layoutSubtreeIfNeeded()
        return max(0, frame.height - contentLayoutRect.maxY)
    }

    override func zoom(_ sender: Any?) {
        guard let visible = (screen ?? NSScreen.main)?.visibleFrame else { return }
        let target = WindowZoomTarget.nextFrame(current: frame, visible: visible)
        setFrame(target, display: true, animate: true)
    }
    override func toggleFullScreen(_ sender: Any?) {}
    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }
    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = QuickLookCoordinator.shared }
    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = nil }
}

final class CompactMainWindowController: NSWindowController, NSWindowDelegate {
    init(dock: DockCoordinator) {
        let baseProfile = MacOSChromeProfile.detect()
        let window = DockWindow(chrome: baseProfile)
        super.init(window: window)
        window.delegate = self
        let effectiveProfile = baseProfile.adjusted(liveTitlebarHeight: window.liveTitlebarHeight)
        let host = NSHostingView(rootView: MainSplitView(dock: dock, avatars: WeComAvatarStore()).ignoresSafeArea()
            .environment(\.chromeProfile, effectiveProfile)
            .environment(\.locale, Locale(identifier: "zh_CN")))
        host.sizingOptions = []
        window.contentView = host
        window.center()
    }

    required init?(coder: NSCoder) { nil }

    func windowWillClose(_ notification: Notification) {
        WindowCoordinator.shared.mainClosed()
    }
}
