import AppKit
import ApplicationServices

private typealias Element = AXUIElement

private extension AXUIElement {
    func get(_ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, name as CFString, &value) == .success else { return nil }
        return value
    }

    func elements(_ key: String) -> [Element]? { get(key) as? [Element] }
    func element(_ key: String) -> Element? {
        guard let item = get(key), CFGetTypeID(item) == AXUIElementGetTypeID() else { return nil }
        return (item as! Element)
    }
    func text(_ key: String) -> String? {
        guard let value = get(key) as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    var children: [Element] { elements(kAXChildrenAttribute) ?? [] }
    var role: String { text(kAXRoleAttribute) ?? "" }
    var label: String? { text(kAXValueAttribute) ?? text(kAXTitleAttribute) ?? text(kAXDescriptionAttribute) }
    var frame: CGRect? {
        guard let pos = get(kAXPositionAttribute), let size = get(kAXSizeAttribute),
              CFGetTypeID(pos) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var p = CGPoint.zero, s = CGSize.zero
        guard AXValueGetValue(pos as! AXValue, .cgPoint, &p), AXValueGetValue(size as! AXValue, .cgSize, &s) else { return nil }
        return CGRect(origin: p, size: s)
    }

    func set(_ key: String, _ value: CFTypeRef) -> Bool {
        AXUIElementSetAttributeValue(self, key as CFString, value) == .success
    }
}

final class LiveWeComAXBackend: WeComAXBackend {
    private struct Pane {
        let table: Element
        let bar: Element?
        let box: CGRect
        var position: Double? {
            guard let bar, bar.get(kAXEnabledAttribute) as? Bool != false else { return nil }
            return (bar.get(kAXValueAttribute) as? NSNumber)?.doubleValue
        }
        func scroll(_ value: Double) throws {
            guard position != nil else { return }
            guard bar?.set(kAXValueAttribute, NSNumber(value: value)) == true else {
                throw DockError("企微滚动条暂不可用，请重试。")
            }
        }
        func rows(visible: Bool) throws -> [Element] {
            if visible, let rows = table.elements(kAXVisibleRowsAttribute), !rows.isEmpty { return rows }
            guard let rows = table.elements(kAXRowsAttribute) ?? table.elements(kAXChildrenAttribute) else {
                throw DockError("无法读取企微消息列表。")
            }
            return rows
        }
    }

    private struct Target {
        let row: Element
        let cell: Element?
        let icon: Element?
        let name: String?
    }

    private let token: CrawlCancellation
    private var app: NSRunningApplication?
    private var window: Element?
    private var left: Pane?
    private var center: Pane?
    private var fields = [Element]()
    private var pinned = [Element]()
    private var conversations = [Element]()
    private var targets = [Target]()
    private var activated = false
    private var rowCache = [CFHashCode: (Target, MessageRow)]()
    private var tableRowCount = 0
    private var initialConversation: String?
    private let unavailable = DockError("请确认企微已登录并打开主窗口，且已授权辅助功能。")

    init(token: CrawlCancellation) { self.token = token }

    func connect() throws {
        try token.check()
        guard AXIsProcessTrusted(), let process = NSRunningApplication.runningApplications(
            withBundleIdentifier: "com.tencent.WeWorkMac").first else { throw unavailable }
        app = process
        rowCache.removeAll()
        let root = AXUIElementCreateApplication(process.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.4)
        let windows = (root.elements(kAXWindowsAttribute) ?? []) + [root.element(kAXMainWindowAttribute)].compactMap { $0 }
        guard let main = windows.first(where: { ["WeCom", "企业微信"].contains($0.text(kAXTitleAttribute) ?? "") }) else {
            throw unavailable
        }
        window = main
        try layout()
        initialConversation = fields.first?.text(kAXValueAttribute)
    }

    private func layout() throws {
        guard let window else { throw unavailable }
        var panes = [Pane](), textFields = [Element](), summaries = [Element]()
        var queue = [window], cursor = 0
        while cursor < queue.count && cursor < 600 {
            try token.check()
            let item = queue[cursor]
            cursor += 1
            let role = item.role
            if role == kAXTextFieldRole { textFields.append(item); continue }
            if role == kAXStaticTextRole { summaries.append(item); continue }
            if ["AXTable", "AXRow", "AXOutline", "AXTextArea", "AXWebArea", "AXButton"].contains(role) { continue }
            let children = item.children
            if role == kAXScrollAreaRole, let table = children.first(where: { $0.role == kAXTableRole }),
               let box = item.frame, box.width > 0 {
                let bar = item.element(kAXVerticalScrollBarAttribute) ?? children.first {
                    $0.role == kAXScrollBarRole && $0.text(kAXOrientationAttribute) != kAXHorizontalOrientationValue
                }
                panes.append(Pane(table: table, bar: bar, box: box))
                continue
            }
            queue += children
        }
        panes.sort { $0.box.minX < $1.box.minX }
        guard let first = panes.first else { throw unavailable }
        left = first
        center = panes.dropFirst().first
        let boundary = center?.box.maxX ?? .greatestFiniteMagnitude
        fields = textFields.filter {
            guard let frame = $0.frame else { return false }
            return frame.midX > first.box.maxX && frame.midX <= boundary
        }.sorted { ($0.frame?.minY ?? 0) < ($1.frame?.minY ?? 0) }
        pinned = summaries.filter { summary in
            guard let frame = summary.frame, let box = center?.box else { return false }
            return frame.midX > box.minX && frame.midX < box.maxX && frame.minY <= box.maxY + 100
        }
    }

    private func descendants(_ root: Element) throws -> [Element] {
        var list = [root], i = 0
        while i < list.count && i < 100 {
            try token.check()
            let node = list[i]
            i += 1
            if !["AXStaticText", "AXButton", "AXImage"].contains(node.role) { list += node.children }
        }
        return list
    }

    func visibleConversations() throws -> [String] {
        guard let left else { throw unavailable }
        conversations = try left.rows(visible: true)
        return try conversations.map { row in
            try descendants(row).first(where: { $0.role == kAXStaticTextRole })?.label ?? ""
        }
    }

    func totalConversationCount() -> Int? {
        guard let table = left?.table else { return nil }
        // Query the AXRows count without transferring every offscreen row.
        var count = 0
        guard AXUIElementGetAttributeValueCount(table, kAXRowsAttribute as CFString, &count) == .success,
              count > 0 else { return nil }
        return count
    }

    func scrollConversations(_ position: Double) throws { try left?.scroll(position) }
    func selectConversation(_ row: Int) throws {
        try token.check()
        guard let left, conversations.indices.contains(row) else { throw unavailable }
        let target = conversations[row]
        guard left.table.set(kAXSelectedRowsAttribute, [target] as CFArray)
            || target.set(kAXSelectedAttribute, kCFBooleanTrue) else { throw DockError("企微未能切换到目标群。") }
        fields.removeAll()
        center = nil
    }

    func header() throws -> String? {
        if fields.isEmpty || center == nil { try layout() }
        guard let value = fields.first?.text(kAXValueAttribute) else { fields.removeAll(); return nil }
        return value
    }

    func scrollMessages(_ position: Double) throws {
        guard let center else { throw unavailable }
        try center.scroll(position)
    }

    func messages() throws -> MessageFrame {
        guard let center else { throw unavailable }
        var rows = [MessageRow]()
        targets.removeAll(keepingCapacity: true)
        let buffer = try center.rows(visible: false)
        tableRowCount = buffer.count
        let visible = Set((center.table.elements(kAXVisibleRowsAttribute) ?? []).map { CFHash($0) })
        var nextCache = [CFHashCode: (Target, MessageRow)]()
        for (index, row) in buffer.enumerated() {
            try token.check()
            let key = CFHash(row)
            // AppKit often exposes the entire loaded history on every scroll step.
            // Refresh viewport and boundary rows, reusing only unchanged offscreen AX objects.
            if index > 0, index < buffer.count - 1, !visible.isEmpty, !visible.contains(key),
               let cached = rowCache[key], CFEqual(cached.0.row, row) {
                nextCache[key] = cached
                targets.append(cached.0)
                rows.append(cached.1)
                continue
            }
            var info = MessageRow(), cell: Element?, icon: Element?
            for node in try descendants(row) {
                switch node.role {
                case "AXCell": if cell == nil { cell = node }
                case "AXStaticText": if let text = node.label { info.texts.append(text) }
                case "AXImage":
                    let labels = [kAXDescriptionAttribute, kAXTitleAttribute, kAXHelpAttribute].compactMap { node.text($0) }
                    info.images += labels
                    if labels.contains(where: { $0.lowercased().contains("file") || $0.contains("文件") }) { icon = node }
                case "AXButton": if info.sender.isEmpty { info.sender = node.text(kAXTitleAttribute) ?? node.label ?? "" }
                default: break
                }
            }
            let target = Target(row: row, cell: cell, icon: icon, name: info.file(inheriting: "")?.filename)
            nextCache[key] = (target, info)
            targets.append(target)
            rows.append(info)
        }
        rowCache = nextCache
        let signature = rows.first.map { ($0.texts + $0.images + [$0.sender]).joined(separator: "|") } ?? ""
        for summary in pinned {
            guard let text = summary.label, text.contains("置顶") || text.lowercased().contains("pinned") else { continue }
            let plain = text.replacingOccurrences(of: #"(?i)^(?:置顶(?:文件)?|pinned(?: file)?)\s*[:：]?\s*"#,
                                                  with: "", options: .regularExpression)
            let parts = plain.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
            let info = MessageRow(texts: parts)
            if let file = info.file(inheriting: ""), !targets.contains(where: { $0.name == file.filename }) {
                targets.append(Target(row: summary, cell: summary, icon: nil, name: file.filename))
                rows.append(info)
            }
        }
        return MessageFrame(rows: rows, position: center.position, topRowSignature: signature)
    }

    private func verified(_ row: Int) throws -> Target {
        try token.check()
        guard targets.indices.contains(row), let name = targets[row].name,
              try descendants(targets[row].row).contains(where: { node in
                  guard node.role == "AXStaticText", let text = node.label else { return false }
                  return text == name || (row >= tableRowCount && text.contains(name))
              })
        else { throw DockError("文件行已变化，请重新抓取。") }
        return targets[row]
    }

    func pressFile(_ row: Int) throws {
        let target = try verified(row)
        _ = AXUIElementPerformAction(target.row, "AXScrollToVisible" as CFString)
        try token.wait(0.06)
        if let pane = center, let rect = (target.icon ?? target.cell)?.frame,
           !pane.box.contains(CGPoint(x: rect.midX, y: rect.midY)), tableRowCount > 1, row < tableRowCount {
            try pane.scroll(Double(row) / Double(tableRowCount - 1))
            try token.wait(0.1)
            _ = AXUIElementPerformAction(target.row, "AXScrollToVisible" as CFString)
            try token.wait(0.06)
        }
        _ = try verified(row)
        for node in [target.cell, target.icon].compactMap({ $0 }) {
            if AXUIElementPerformAction(node, kAXPressAction as CFString) == .success { return }
        }
    }

    func clickFile(_ row: Int) throws {
        guard let app, let window, let center else { throw unavailable }
        let target = try verified(row)
        activated = true
        app.activate(options: [])
        _ = AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        try token.wait(0.18)
        _ = try verified(row)
        guard app.isActive, let rect = (target.icon ?? target.cell)?.frame, center.box.contains(CGPoint(x: rect.midX, y: rect.midY))
        else { throw DockError("企微文件未显示在可点击区域，请重新抓取。") }
        let point = CGPoint(x: rect.midX, y: rect.midY)
        var hit: Element?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &hit) == .success
        else { throw unavailable }
        var inRow = false
        for _ in 0..<10 {
            guard let node = hit else { break }
            if CFEqual(node, target.row) { inRow = true; break }
            hit = node.element(kAXParentAttribute)
        }
        guard inRow else { throw DockError("目标文件被遮挡，已取消点击。") }
        for count in 1...2 {
            try token.check()
            for type: CGEventType in [.leftMouseDown, .leftMouseUp] {
                guard let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point,
                                          mouseButton: .left) else { throw unavailable }
                event.setIntegerValueField(.mouseEventClickState, value: Int64(count))
                event.postToPid(app.processIdentifier)
            }
        }
    }

    func restoreFocus() {
        if activated {
            activated = false
            NSRunningApplication.current.activate(options: [])
        }
    }
}
