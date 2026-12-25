import Foundation

struct CrawlResult {
    let entries: [CrawledFileEntry]
    let complete: Bool
}

final class WeComAutoCrawler {
    private let backend: WeComAXBackend
    private let token: CrawlCancellation
    private let sleep: (Double) throws -> Void
    private let normalize = WeComAccessibilityObserver.normalized
    private var selected = ""

    init(backend: WeComAXBackend, token: CrawlCancellation, wait: ((Double) throws -> Void)? = nil) {
        self.backend = backend
        self.token = token
        sleep = wait ?? token.wait
    }

    private func pause(_ duration: Double) throws {
        try token.check()
        try sleep(duration)
        try token.check()
    }

    private func select(_ group: GroupChat, progress: (Double) -> Void = { _ in }) throws {
        try token.check()
        try backend.connect()
        selected = normalize(group.name)
        func selectVisible(_ rows: [String]) throws -> Bool {
            try token.check()
            let matches = rows.indices.filter { normalize(rows[$0]) == selected }
            guard matches.count < 2 else { throw DockError("企微中有同名会话，无法安全选择群聊。") }
            guard let row = matches.first else { return false }
            try backend.selectConversation(row)
            for _ in 0..<25 {
                try pause(0.08)
                if try backend.header().map(normalize) == selected { return true }
            }
            throw DockError("未能确认企微群聊标题，请稍后再试。")
        }

        let visible = try backend.visibleConversations()
        if try selectVisible(visible) { return }
        // Advance by 65% of a viewport to overlap adjacent pages, including partial rows.
        let step: Double
        if let total = backend.totalConversationCount(), total > 0 {
            step = max(0.02, min(0.08, Double(visible.count) / Double(total) * 0.65))
        } else {
            step = 0.05
        }
        // The minimum step bounds the sweep to 51 stops including both endpoints.
        let last = Int(ceil(1 / step))
        for index in 0...last {
            try token.check()
            try backend.scrollConversations(index == last ? 1 : Double(index) * step)
            try pause(0.09)
            progress(0.05 + 0.17 * Double(index) / Double(max(1, last)))
            if try selectVisible(backend.visibleConversations()) { return }
        }
        throw DockError("在企微会话列表中未找到该群。")
    }

    private func confirm() throws {
        try token.check()
        guard try backend.header().map(normalize) == selected else { throw DockError("当前企微会话已改变，已停止操作。") }
    }

    private func restoreBottom() {
        if (try? backend.header().map(normalize)) == selected { try? backend.scrollMessages(1) }
    }

    func crawl(_ group: GroupChat, progress: (CrawlProgress) -> Void = { _ in }) throws -> CrawlResult {
        var maxFraction = 0.0
        func report(_ update: CrawlProgress) {
            maxFraction = max(maxFraction, update.fraction)
            progress(CrawlProgress(stage: update.stage, discoveredCount: update.discoveredCount,
                                   pagesScanned: update.pagesScanned, fraction: maxFraction))
        }
        func locating(_ fraction: Double) {
            report(CrawlProgress(stage: "定位中", discoveredCount: 0, pagesScanned: 0, fraction: fraction))
        }
        locating(0.04)
        try select(group, progress: locating)
        defer { restoreBottom() }
        report(CrawlProgress(stage: "抓取中", discoveredCount: 0, pagesScanned: 0, fraction: 0.24))
        return try sweep(progress: report, target: nil)
    }

    // A download search leaves the matching frame in place until the action has fired.
    private var locatedRow: Int?
    private func sweep(progress: (CrawlProgress) -> Void, target: BindingRecord?) throws -> CrawlResult {
        let started = ProcessInfo.processInfo.systemUptime
        var entries = [CrawledFileEntry](), seen = Set<[String]>()
        var pages = 1
        locatedRow = nil
        func finish(complete: Bool) -> CrawlResult {
            progress(CrawlProgress(stage: "完成", discoveredCount: entries.count, pagesScanned: pages, fraction: 1))
            return CrawlResult(entries: entries, complete: complete)
        }
        func band(_ page: Int) -> Double {
            0.58 + 0.36 * (1 - exp(-Double(page - 1) / 5))
        }
        var fraction = 0.26
        func read(_ position: Double? = nil) throws -> MessageFrame {
            try confirm()
            if let position {
                try backend.scrollMessages(position)
                try pause(position == 1 ? 0.15 : 0.075)
            }
            let frame = try backend.messages()
            try confirm()
            var date = ""
            for (row, message) in frame.rows.enumerated() {
                try token.check()
                guard let entry = message.file(inheriting: date) else {
                    if let value = message.dateLabel { date = value }
                    continue
                }
                if let target, entry.filename == target.id.name {
                    let size = target.entry?.sizeText ?? ""
                    let sameSize = size.isEmpty ? (entry.sizeRange?.contains(target.size) ?? true) : entry.sizeText == size
                    let sender = target.entry?.sender ?? ""
                    let time = target.entry?.timeText ?? ""
                    if sameSize && (sender.isEmpty || sender == entry.sender)
                        && (time.isEmpty || entry.timeText.isEmpty || time == entry.timeText) {
                        locatedRow = row
                        break
                    }
                }
                if seen.insert(entry.key).inserted { entries.append(entry) }
            }
            progress(CrawlProgress(stage: "抓取中", discoveredCount: entries.count, pagesScanned: pages, fraction: fraction))
            return frame
        }
        var top = try read(1)
        if top.position != nil {
            for value in [0.8, 0.6, 0.4, 0.2, 0.0] where locatedRow == nil {
                fraction = 0.26 + 0.32 * (1 - value)
                top = try read(value)
            }
        }
        var stable = 0
        while locatedRow == nil, top.position != nil, stable < 2 {
            try token.check()
            if pages >= 45 || ProcessInfo.processInfo.systemUptime - started >= 30 {
                return finish(complete: false)
            }
            try pause(0.35)
            let probe = try read()
            if locatedRow != nil { break }
            let position = probe.position ?? 0
            if position > 0.02 || probe.topRowSignature != top.topRowSignature {
                stable = 0
                pages += 1
                var cursor = min(1, position)
                repeat {
                    cursor = max(0, cursor - 0.15)
                    let portion = position > 0 ? 1 - cursor / position : 1
                    fraction = band(pages) + (band(pages + 1) - band(pages)) * portion
                    top = try read(cursor)
                } while cursor > 0 && locatedRow == nil
            } else if position <= 0.015 {
                stable += 1
                top = probe
            } else {
                stable = 0
                top = try read(0)
            }
        }
        return finish(complete: true)
    }

    func downloadCloudFile(_ record: BindingRecord, group: GroupChat, profile: URL) throws -> HistoricalCacheFile {
        try select(group)
        defer { backend.restoreFocus(); restoreBottom() }
        _ = try sweep(progress: { _ in }, target: record)
        guard let row = locatedRow else { throw DockError("企微中未找到对应版本，文件可能已过期。") }
        let monitor = try DownloadMonitor(profile: profile, record: record)
        try confirm()
        try backend.pressFile(row)
        var started = false, clicked = false, timeout = 100
        // A growing download renews the 25-second idle timeout. Also cap total waiting at five minutes.
        for tick in 1...1200 {
            try pause(tick == 5 ? 0.2 : 0.25)
            let state = try monitor.poll()
            try token.check()
            if let file = state.completed { return file }
            if state.changed {
                started = true
                timeout = tick + 100
                backend.restoreFocus()
            }
            if !started && !clicked && tick >= 5 {
                try confirm()
                try backend.clickFile(row)
                clicked = true
            }
            if tick >= timeout { break }
        }
        throw DockError(record.entry?.isWeDrive == true
            ? "微盘文档未生成本地文件，请检查微盘下载权限。"
            : "企微下载超时，文件可能已过期或暂时不可用。")
    }
}

private final class DownloadMonitor {
    let root: URL
    let record: BindingRecord
    private var baseline = [URL: DiskEntry]()
    private var previous = [URL: DiskEntry]()
    private var pending: DiskEntry?

    init(profile: URL, record: BindingRecord) throws {
        self.record = record
        root = profile.appendingPathComponent("Caches/Files")
        try load()
        baseline = previous
    }

    private func load() throws {
        guard root.isPlainDirectory else { previous = [:]; return }
        guard root.deletingLastPathComponent().isPlainDirectory else { throw DockError("缓存目录不可用。") }
        previous = Dictionary(uniqueKeysWithValues: try CacheFilesScanner.entries(root).map { ($0.url, $0) })
    }

    func poll() throws -> (completed: HistoricalCacheFile?, changed: Bool) {
        let last = previous
        try load()
        var growing = false, partial = false
        var candidates = [DiskEntry]()
        for (url, entry) in previous {
            let name = url.lastPathComponent.normalized
            guard entry.size != baseline[url]?.size || entry.date != baseline[url]?.date else { continue }
            if url.pathExtension.lowercased() == "wxworkdownload" {
                let target = url.deletingPathExtension().lastPathComponent.normalized == record.id.name
                    || url.deletingLastPathComponent().lastPathComponent == record.id.md5
                if target {
                    partial = true
                    if entry.size > (last[url]?.size ?? -1) { growing = true }
                }
                continue
            }
            guard name == record.id.name, !["tmp", "part"].contains(url.pathExtension.lowercased()),
                  record.sizeRange?.contains(entry.size) ?? (record.isCloudOnly || entry.size == record.size) else { continue }
            candidates.append(entry)
        }
        guard !partial, candidates.count == 1, let entry = candidates.first else { pending = nil; return (nil, growing) }
        guard pending?.url == entry.url, pending?.size == entry.size, pending?.date == entry.date else {
            pending = entry
            return (nil, true)
        }
        let md5 = try FileDigest.md5(entry.url)
        let parentHash = entry.url.deletingLastPathComponent().lastPathComponent.lowercased()
        if parentHash.isMD5 && md5 != parentHash { return (nil, false) }
        if record.id.md5.isMD5 && record.id.md5 != md5 { throw DockError("下载的文件版本与记录不符。") }
        let month = entry.url.pathComponents.dropFirst(root.pathComponents.count).first ?? "其他"
        return (HistoricalCacheFile(url: entry.url, md5: md5, size: entry.size, date: entry.date, month: month), true)
    }
}
