import SwiftUI
import WeComGroupDockCore

struct SidebarSplitHandle: View {
    let width: Double
    let total: Double
    @Binding var live: Double?
    let commit: (Double) -> Void
    @Environment(\.glassTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    @State private var hovered = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [.clear, .white.opacity(scheme == .dark ? 0.16 : 0.55), .clear],
                           startPoint: .top, endPoint: .bottom).frame(width: 0.5)
            Glass.capsule.fill(theme.accent.opacity(0.55)).frame(width: 2, height: 36)
                .opacity(hovered || live != nil ? 1 : 0)
                .animation(Glass.hover, value: hovered || live != nil)
            CursorStrip(width: width, hover: { hovered = $0 }) { proposed, finished in
                let next = AppSettings.clampedWidth(proposed, total: total)
                if finished { commit(next); live = nil } else { live = next }
            }
        }.frame(width: 8)
    }
}

private struct CursorStrip: NSViewRepresentable {
    let width: Double
    let hover: (Bool) -> Void
    let drag: (Double, Bool) -> Void

    func makeNSView(context: Context) -> Handle { Handle() }
    func updateNSView(_ view: Handle, context: Context) { view.parent = self }

    final class Handle: NSView {
        var parent: CursorStrip?
        private var origin: Double?
        override var mouseDownCanMoveWindow: Bool { false }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .resizeLeftRight) }
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            for area in trackingAreas where area.owner === self { removeTrackingArea(area) }
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.inVisibleRect, .activeAlways, .mouseEnteredAndExited, .cursorUpdate],
                                           owner: self))
            window?.invalidateCursorRects(for: self)
        }
        override func cursorUpdate(with event: NSEvent) { NSCursor.resizeLeftRight.set() }
        override func mouseEntered(with event: NSEvent) { parent?.hover(true) }
        override func mouseExited(with event: NSEvent) { parent?.hover(false) }
        override func mouseDown(with event: NSEvent) {
            origin = parent.map { $0.width - event.locationInWindow.x }
        }
        override func mouseDragged(with event: NSEvent) {
            NSCursor.resizeLeftRight.set()
            if let origin { parent?.drag(origin + event.locationInWindow.x, false) }
        }
        override func mouseUp(with event: NSEvent) {
            if let origin { parent?.drag(origin + event.locationInWindow.x, true) }
            origin = nil
            window?.invalidateCursorRects(for: self)
        }
    }
}
