import Foundation
@testable import WeComGroupDockCore

enum AttributionTests {
    static func workflow() throws {
        let f = try Fixture()
        let snapshot = f.profile.appendingPathComponent("conv_snapshot")
        let bytes = SnapshotTests.frame(SnapshotTests.chat(3))
        try bytes.write(to: snapshot, options: .atomic)
        var worker = DockWorker(locator: f.locator, store: f.db)
        func scan() throws -> GroupState {
            let state = try worker.scan()
            guard let group = state.groups.first, state.issue == nil else {
                throw FailedCheck(state.issue ?? "Missing group")
            }
            return group
        }
        try check(try scan().files.first?.cache == nil)
        _ = try f.cache("报告.pdf")
        try check(try scan().files.first?.status == .needsFolder)
        try worker.choose(f.destination, profile: "42", group: 3)
        let configured = try scan()
        try check(configured.pending.count == 1 && configured.recursive)
        guard let item = configured.pending.first, let cache = item.cache else { throw FailedCheck("Missing cache") }
        let folder = try worker.destination(configured, profile: "42", custom: nil)
        _ = try worker.save(item, cache: cache, folder: folder, profile: "42", policy: .rename)
        try SnapshotTests.frame(SnapshotTests.chat(3, kind: 2)).write(to: snapshot, options: .atomic)
        worker = DockWorker(locator: f.locator, store: try AppDatabase(url: f.store))
        guard let path = try scan().files.first?.status.matchedURL else { throw FailedCheck("Missing copy") }
        try check(path.lastPathComponent == "报告.pdf")
        try f.manager.removeItem(at: path)
        try check(try scan().pending.count == 1)
        try f.manager.removeItem(at: f.destination)
        try check(try scan().unavailable)
        try check(try f.db.records("42").count == 1)
    }

    static func persistence() throws {
        let f = try Fixture(), file = try f.cache()
        var prefs = GroupPreferences()
        prefs.hidden = true
        prefs.bookmark = Data([0, 1, 255])
        try f.db.put(prefs, key: "prefs")
        let entry = file.binding(.max, .manual)
        try f.db.bind(entry, profile: "p")
        try f.db.log(entry.id, profile: "p", path: "a", result: "saved")
        f.db = try AppDatabase(url: f.store)
        let loaded = try f.db.get("prefs", fallback: GroupPreferences())
        try check(loaded.hidden && loaded.bookmark == prefs.bookmark)
        try check(try f.db.records("p").first?.id == entry.id)
        try check(try f.db.records("q").isEmpty)
        var result = ""
        try f.db.run("SELECT result FROM copy_history") { result = column($0) }
        try check(result == "saved")
        try rejects {
            try f.db.transaction {
                try f.db.bind(entry, profile: "q")
                throw FailedCheck("rollback")
            }
        }
        try check(try f.db.records("q").isEmpty)
    }


    static func legacy() throws {
        let old = Data(#"{"hidden":true,"keywords":"obsolete","recursive":false}"#.utf8)
        let prefs = try JSONDecoder().decode(GroupPreferences.self, from: old)
        try check(prefs.hidden && prefs.recursive == false)
        let settings = Data(#"{"recursive":true,"accessibility":true,"follow":false,"policy":"自动重命名"}"#.utf8)
        let restored = try JSONDecoder().decode(AppSettings.self, from: settings)
        try check(!restored.follow && restored.keepManagerInBackground)
        for raw in ["manual_claim", "chat_files_ax", "active_window_ax", "conv_snapshot"] {
            try check(AttributionSource(rawValue: raw) != nil)
        }
    }

    static func replacement() throws {
        let f = try Fixture()
        let old = try f.cache("old.pdf"), fresh = try f.cache("new.pdf", text: "123456")
        let forwarded = old.binding(2, .snapshot)
        try f.db.bind(old.binding(1, .manual), profile: "p")
        try f.db.bind(forwarded, profile: "p")
        try f.db.bind(fresh.binding(1, .snapshot), profile: "p")
        try f.db.put("pref", key: "keep")
        try f.db.log(forwarded.id, profile: "p", path: "target", result: "saved")
        let entries = [CrawledFileEntry(filename: "remote.pdf", sizeText: "12K")]
        let records = CrawledFileMatcher.match(groupId: 1, entries: entries, cache: [])
        try f.db.replaceCrawledBindings(profile: "p", groupId: 1, records: records, complete: false)
        try check(try f.db.crawlState(profile: "p", groupId: 1) == nil)
        try check(try f.db.records("p").count == 4)
        try f.db.replaceCrawledBindings(profile: "p", groupId: 1, records: records)
        f.db = try AppDatabase(url: f.store)
        let state = try f.db.crawlState(profile: "p", groupId: 1)
        try check(state?.fileCount == 1 && state?.source == .autoCrawl)
        try check(try f.db.crawlState(profile: "q", groupId: 1) == nil)
        try check(try f.db.records("p").count == 3)
        try check(try f.db.get("keep", fallback: "") == "pref")
        var history = ""
        try f.db.run("SELECT result FROM copy_history") { history = column($0) }
        try check(history == "saved")
        try rejects { try f.db.replaceCrawledBindings(profile: "p", groupId: 1, records: [forwarded]) }
        try f.db.replaceCrawledBindings(profile: "p", groupId: 1, records: [])
        try check(try Set(f.db.records("p").map(\.id)) == [forwarded.id, fresh.binding(1, .snapshot).id])
    }

    static func layers() throws {
        let f = try Fixture(), cache = try f.cache()
        let chats = [1, 2].map { (id: UInt64) in
            GroupChat(id: id, name: "组\(id)", memberCount: 2, isPinned: false, lastActiveAt: Date(),
                      attachment: cache.binding(id, .snapshot))
        }
        let engine = FileAttributionEngine([cache])
        let records = try engine.learn(profile: "p", db: f.db, groups: chats)
        try check(records.count == 2 && records.allSatisfy { engine.match($0)?.url == cache.url })
        let fallback = BindingRecord(id: FileID(group: 4, md5: "different", name: cache.name),
                                     size: cache.size, timestamp: Date(), source: .snapshot)
        try check(engine.match(fallback)?.url == cache.url)
        let rows = [CrawledFileEntry(filename: "cloud.txt", sizeText: "3B")]
        try f.db.replaceCrawledBindings(profile: "p", groupId: 1, records: CrawledFileMatcher.match(groupId: 1, entries: rows, cache: []))
        let landed = try f.cache("cloud.txt", text: "abc")
        let updated = try FileAttributionEngine([cache, landed]).learn(profile: "p", db: f.db, groups: chats)
        try check(updated.count == 3 && updated.allSatisfy { !$0.isCloudOnly })
        try check(try !f.db.records("p").contains(where: \.isCloudOnly))
    }

    static func names() throws {
        for title in [" 设计组 (23)", "设计组（23） ", "设计组(23)"] {
            try check(WeComAccessibilityObserver.normalized(title) == "设计组")
        }
    }
}
