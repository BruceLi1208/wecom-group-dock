import Foundation
@testable import WeComGroupDockCore

private final class MockAX: WeComAXBackend {
    var left = [Double]()
    var selected: Int?
    var total: Int?
    var targetIndex = 47
    var visibleCount = 12
    private var firstVisible = 0
    var confirmed = true
    var messageScroll = [Double]()
    var presses = 0, clicks = 0, restores = 0, probes = 0
    var paginated = true, perpetual = false, signatureOnly = false
    var rows = [MessageRow(texts: ["Dec 13 9:56 PM"]),
                MessageRow(texts: ["Notes.pdf", "3B"], images: ["file pdf emphasized"], sender: "Alice")]
    var offset: Double = 1
    var older = false
    var rebound = false
    func connect() throws {}
    func totalConversationCount() -> Int? { total }
    func visibleConversations() throws -> [String] {
        guard let total else { return (left.last ?? 0) >= 0.36 ? ["other", "数学（23）"] : ["other"] }
        firstVisible = Int((left.last ?? 0) * Double(total - visibleCount))
        return (0..<visibleCount).map { firstVisible + $0 == targetIndex ? "数学（23）" : "other" }
    }
    func scrollConversations(_ position: Double) throws { left.append(position) }
    func selectConversation(_ row: Int) throws { selected = firstVisible + row }
    func header() throws -> String? { selected == (total == nil ? 1 : targetIndex) && confirmed ? "数学 (23)" : "other" }
    func scrollMessages(_ position: Double) throws {
        messageScroll.append(position)
        offset = position
    }
    func messages() throws -> MessageFrame {
        if rebound {
            rebound = false
            older = true
            if !signatureOnly { offset = 0.5 }
        }
        let olderRows = [MessageRow(texts: ["Old.zip", "1.2GB", "Yesterday", "微盘"], images: ["文件"], sender: "B")]
        return MessageFrame(rows: older ? olderRows + rows : rows, position: paginated ? offset : nil,
                            topRowSignature: older ? "old" : "new")
    }
    func wait(_ duration: Double) {
        if duration == 0.35 {
            probes += 1
            rebound = probes == 1 || perpetual
        }
    }
    func pressFile(_ row: Int) throws { presses += 1 }
    func clickFile(_ row: Int) throws { clicks += 1 }
    func restoreFocus() { restores += 1 }
}

enum WeComAutoCrawlerTests {
    static var group: GroupChat {
        GroupChat(id: 42, name: "数学", memberCount: 23, isPinned: true, lastActiveAt: Date())
    }

    static func adaptiveSidebar() throws {
        var target = group
        target.isPinned = false
        let mock = MockAX()
        mock.total = 240
        mock.paginated = false
        let crawler = WeComAutoCrawler(backend: mock, token: CrawlCancellation(), wait: mock.wait)
        // Row 47 appears at 0.18 but neither 0.12 nor 0.24 in a 12-row viewport.
        _ = try crawler.crawl(target)
        try check(mock.selected == 47 && mock.left.first == 0)
        try check(mock.left.count > 1 && abs(mock.left[1] - 0.0325) < 0.00001)

        for index in 0..<250 {
            let list = MockAX()
            list.total = 250
            list.targetIndex = index
            list.paginated = false
            _ = try WeComAutoCrawler(backend: list, token: CrawlCancellation(), wait: list.wait).crawl(target)
            try check(list.selected == index && list.left.count <= 55)
            if index == 0 { try check(list.left.isEmpty) }
            if index == 249 { try check(list.left.last == 1) }
        }
    }

    static func sidebarBounds() throws {
        for (total, expected) in [(20, 0.08), (1000, 0.02)] {
            let mock = MockAX()
            mock.total = total
            mock.targetIndex = total
            let crawler = WeComAutoCrawler(backend: mock, token: CrawlCancellation(), wait: mock.wait)
            try rejects { try crawler.crawl(group) }
            try check(mock.left.first == 0 && mock.left.last == 1 && mock.left.count <= 55)
            try check(mock.left.count > 1 && mock.left[1] == expected)
        }
    }

    static func progress() throws {
        for bounded in [false, true] {
            let mock = MockAX()
            mock.perpetual = bounded
            var updates = [CrawlProgress]()
            let crawler = WeComAutoCrawler(backend: mock, token: CrawlCancellation(), wait: mock.wait)
            let result = try crawler.crawl(group) { updates.append($0) }
            let values = updates.map(\.fraction)
            try check(values == values.sorted() && values.first == 0.04 && values.last == 1)
            try check(Set(values.filter { $0 >= 0.05 && $0 <= 0.22 }).count == mock.left.count)
            try check(values.contains(0.24) && Set(values.filter { $0 >= 0.26 && $0 < 0.59 }).count == 6)
            try check(Set(updates.filter { $0.pagesScanned == 2 && $0.fraction < 1 }.map(\.fraction)).count >= 4)
            try check(updates.last?.discoveredCount == result.entries.count && result.complete != bounded)
        }
    }

    static func saveProgress() throws {
        let f = try Fixture()
        let local = try f.cache("A.pdf"), remote = try f.cache("B.doc")
        let items = [GroupFileRecord(binding: remote.binding(42, .autoCrawl), cache: nil, status: .unsavedCloud(conflict: false)),
                     GroupFileRecord(binding: local.binding(42, .autoCrawl), cache: local, status: .unsaved(conflict: false))]
        var values = [Double](), titles = [String](), names = [String]()
        _ = try FileSaveBatch.run(items, token: CrawlCancellation(), download: { _ in remote }, copy: { _, _ in true },
                                  progress: { values.append($0); titles.append($1); names.append($2) }, copied: { _ in })
        try check(values == [0.075, 0.5, 0.575, 1])
        try check(titles == ["保存中 1/2", "保存中 1/2", "下载中 2/2", "下载中 2/2"])
        try check(names == ["A.pdf", "A.pdf", "B.doc", "B.doc"])
    }

    static func sweep() throws {
        for signatureOnly in [false, true] {
            let mock = MockAX()
            mock.signatureOnly = signatureOnly
            var pages = 0
            let crawler = WeComAutoCrawler(backend: mock, token: CrawlCancellation(), wait: mock.wait)
            let result = try crawler.crawl(group) { pages = $0.pagesScanned }
            try check(result.complete && result.entries.count == 2 && pages == 2)
            try check(mock.selected == 1 && mock.left == (0...8).map { Double($0) * 0.05 })
            try check(mock.messageScroll.starts(with: [1, 0.8, 0.6, 0.4, 0.2, 0]) && mock.messageScroll.last == 1)
            try check(mock.probes == 3)
            try check(result.entries[0].timeText == "Dec 13 9:56 PM" && result.entries[0].sender == "Alice")
            try check(result.entries[1].isWeDrive && result.entries[1].filename == "Old.zip")
        }
    }

    static func safety() throws {
        let mock = MockAX()
        mock.confirmed = false
        let crawler = WeComAutoCrawler(backend: mock, token: CrawlCancellation(), wait: mock.wait)
        try rejects { try crawler.crawl(group) }
        try check(mock.messageScroll.isEmpty)
        mock.confirmed = true
        mock.perpetual = true
        try check(try !crawler.crawl(group).complete)
        try check(mock.probes == 44 && mock.messageScroll.last == 1)
    }

    static func extraction() throws {
        for row in [MessageRow(texts: ["hello"], images: ["avatar"]),
                    MessageRow(texts: ["image.png"], images: ["emoji"]),
                    MessageRow(texts: ["Yesterday", "36K"]), MessageRow(texts: ["system message"])] {
            try check(row.file(inheriting: "") == nil)
        }
        let row = MessageRow(texts: ["WeDrive", "Slides (1).pptx", "34.8M", "Tuesday 6:28 PM"],
                             images: ["file powerpoint emphasized"], sender: "Teacher")
        let entry = row.file(inheriting: "Yesterday")
        try check(entry?.filename == "Slides (1).pptx" && entry?.timeText == "Tuesday 6:28 PM")
        try check(entry?.sizeText == "34.8M" && entry?.sender == "Teacher" && entry?.isWeDrive == true)
        try check(MessageRow(texts: ["Lesson.pdf", "229K"]).file(inheriting: "12/14")?.timeText == "12/14")
        try check(MessageRow(texts: ["Notes.pdf"], images: ["file pdf"]).file(inheriting: "") != nil)
    }

    static func cancellation() throws {
        let mock = MockAX(), token = CrawlCancellation()
        let crawler = WeComAutoCrawler(backend: mock, token: token) { duration in
            if duration == 0.35 {
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.01) { token.cancel() }
                try token.wait(duration)
            }
        }
        let start = Date()
        do { _ = try crawler.crawl(group); throw FailedCheck("Expected cancellation") }
        catch is CancellationError {}
        try check(Date().timeIntervalSince(start) < 0.1 && mock.messageScroll.last == 1)
    }

    static func download() throws {
        for fallback in [false, true] {
            let f = try Fixture(), mock = MockAX()
            let worker = DockWorker(locator: f.locator, store: f.db)
            let custom = f.root.appendingPathComponent("custom")
            try f.manager.createDirectory(at: custom, withIntermediateDirectories: true)
            try worker.choose(f.destination, profile: "42", group: group.id)
            let final = f.profile.appendingPathComponent("Caches/Files/2026-12/blob/Notes.pdf")
            let partial = final.appendingPathExtension("wxworkdownload")
            mock.paginated = false
            var tick = 0
            let crawler = WeComAutoCrawler(backend: mock, token: CrawlCancellation()) { _ in
                guard mock.presses > 0, !fallback || mock.clicks > 0 else { return }
                tick += 1
                if tick == 1 { try f.write(partial, "a") }
                if tick == 2 { try f.write(partial, "abc") }
                if tick == 3 { try f.manager.moveItem(at: partial, to: final) }
            }
            let result = try crawler.crawl(group)
            let record = CrawledFileMatcher.match(groupId: 42, entries: result.entries, cache: [])[0]
            try f.db.bind(record, profile: "42")
            let item = GroupFileRecord(binding: record, cache: nil, status: .unsavedCloud(conflict: false))
            let state = GroupState(group: group, prefs: GroupPreferences(), folder: f.destination,
                                   recursive: true, files: [item])
            let file = try crawler.downloadCloudFile(record, group: group, profile: f.profile)
            try check(file.size == 3 && file.name == "Notes.pdf" && tick >= 4)
            try check(mock.presses == 1 && mock.clicks == (fallback ? 1 : 0) && mock.restores > 0)
            for destination in [nil, custom] {
                let folder = try worker.destination(state, profile: "42", custom: destination)
                try check(try worker.save(item, cache: file, folder: folder, profile: "42", policy: .rename))
                try check(try String(contentsOf: (destination ?? f.destination).appendingPathComponent("Notes.pdf")) == "abc")
            }
            try check(try f.db.records("42").first?.id.md5 == file.md5)
            try check(try worker.destination(state, profile: "42", custom: nil).path == f.destination.path)
            try check(try String(contentsOf: final) == "abc")
        }
    }

    static func mixed() throws {
        let f = try Fixture()
        let a = try f.cache("Local.pdf", text: "local"), b = try f.cache("Remote.pdf", text: "remote")
        let records = CrawledFileMatcher.match(groupId: 42, entries: [
            CrawledFileEntry(filename: "Expired.pdf"), CrawledFileEntry(filename: "Remote.pdf"),
            CrawledFileEntry(filename: "Local.pdf")], cache: [a])
        let items = records.map { GroupFileRecord(binding: $0, cache: $0.isCloudOnly ? nil : a,
                                                 status: $0.isCloudOnly ? .unsavedCloud(conflict: false) : .unsaved(conflict: false)) }
        let worker = DockWorker(locator: f.locator, store: f.db)
        var order = [String]()
        let batch = try FileSaveBatch.run(items, token: CrawlCancellation(), download: { item in
            if item.name == "Expired.pdf" { throw DockError("文件已过期") }
            return b
        }, copy: { item, file in
            try worker.save(item, cache: file, folder: f.destination, profile: "42", policy: .rename)
        }, progress: { _, _, name in order.append(name) }, copied: { _ in })
        try check(order == ["Local.pdf", "Local.pdf", "Expired.pdf", "Expired.pdf", "Remote.pdf", "Remote.pdf"])
        try check(batch.saved == 2 && batch.errors.count == 1 && batch.summary.contains("已过期"))
        try check(try f.manager.contentsOfDirectory(atPath: f.destination.path).sorted() == ["Local.pdf", "Remote.pdf"])
    }

    static func growing() throws {
        let f = try Fixture(), mock = MockAX()
        mock.paginated = false
        let file = f.profile.appendingPathComponent("Caches/Files/2026-12/blob/Notes.pdf")
        let partial = file.appendingPathExtension("wxworkdownload")
        var ticks = 0
        let crawler = WeComAutoCrawler(backend: mock, token: CrawlCancellation()) { _ in
            guard mock.presses > 0 else { return }
            ticks += 1
            if ticks == 1 { try f.write(partial, "a") }
            if ticks == 75 { try f.write(partial, "ab") }
            if ticks == 104 { try f.write(file, "abc") }
            if ticks == 110 { try f.manager.removeItem(at: partial) }
        }
        let record = CrawledFileMatcher.match(groupId: 42, entries: try crawler.crawl(group).entries, cache: [])[0]
        let landed = try crawler.downloadCloudFile(record, group: group, profile: f.profile)
        try check(landed.size == 3 && mock.clicks == 0 && ticks >= 111)
    }

    static func expiry() throws {
        let f = try Fixture(), mock = MockAX()
        mock.paginated = false
        mock.rows = [MessageRow(texts: ["WeDrive", "Notes.pdf", "3B"])]
        let crawler = WeComAutoCrawler(backend: mock, token: CrawlCancellation(), wait: mock.wait)
        let entries = try crawler.crawl(group).entries
        let record = CrawledFileMatcher.match(groupId: 42, entries: entries, cache: [])[0]
        do {
            _ = try crawler.downloadCloudFile(record, group: group, profile: f.profile)
            throw FailedCheck("Expected expired file")
        } catch let error as DockError {
            try check(error.localizedDescription.contains("微盘"))
        }
    }
}
