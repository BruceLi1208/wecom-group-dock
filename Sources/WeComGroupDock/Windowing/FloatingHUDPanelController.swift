import SwiftUI
import WeComGroupDockCore
import QuickLookUI

private final class HUDPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }
    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = QuickLookCoordinator.shared }
    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = nil }
}

final class FloatingHUDPanelController: NSWindowController, NSWindowDelegate {
    private let dock: DockCoordinator
    private let defaults = UserDefaults.standard
    private var collapsed: Bool { defaults.bool(forKey: "collapsed") }

    init(dock: DockCoordinator) {
        self.dock = dock
        let panel = HUDPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                             backing: .buffered, defer: false)
        super.init(window: panel)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 900, height: 700)
        let position = defaults.string(forKey: "hudOrigin").map(NSPointFromString)
            ?? NSPoint(x: screen.maxX - 380, y: screen.maxY - 530)
        apply(position)
        panel.delegate = self
    }

    required init?(coder: NSCoder) { nil }

    func toggle() {
        guard let frame = window?.frame else { return }
        defaults.set(!collapsed, forKey: "collapsed")
        let size = dimensions
        apply(NSPoint(x: frame.maxX - size.width, y: frame.maxY - size.height))
    }

    private var dimensions: NSSize {
        collapsed ? NSSize(width: 158, height: 38) : NSSize(width: 360, height: 500)
    }

    private func apply(_ point: NSPoint) {
        guard let window else { return }
        var frame = NSRect(origin: point, size: dimensions)
        let screen = NSScreen.screens.max {
            $0.frame.intersection(frame).area < $1.frame.intersection(frame).area
        }?.visibleFrame ?? frame
        frame.origin.x = max(screen.minX, min(frame.minX, screen.maxX - frame.width))
        frame.origin.y = max(screen.minY, min(frame.minY, screen.maxY - frame.height))
        let host = NSHostingView(rootView: FloatingHUDView(dock: dock, collapsed: collapsed)
            .environment(\.locale, Locale(identifier: "zh_CN")))
        host.sizingOptions = []
        window.contentView = host
        window.setFrame(frame, display: true)
        defaults.set(NSStringFromPoint(frame.origin), forKey: "hudOrigin")
    }

    func windowDidMove(_ notification: Notification) {
        if let origin = window?.frame.origin { defaults.set(NSStringFromPoint(origin), forKey: "hudOrigin") }
    }
}

private extension NSRect {
    var area: CGFloat { isNull ? 0 : width * height }
}
