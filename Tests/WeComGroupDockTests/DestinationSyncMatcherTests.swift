import Foundation
@testable import WeComGroupDockCore

enum MatcherTests {
    static func cloud() throws {
        let f = try Fixture()
        let entries = [CrawledFileEntry(filename: "é.pdf", sizeText: "36K"), CrawledFileEntry(filename: "notes.pdf")]
        let records = CrawledFileMatcher.match(groupId: 1, entries: entries, cache: [])
        let url = try f.write(f.destination.appendingPathComponent("sub/e\u{301}.pdf"), "wrong")
        try f.write(f.destination.appendingPathComponent("notes.pdf"), "unknown size")
        let first = try DestinationSyncMatcher(folder: f.destination, recursive: true, db: f.db)
        try check(first.status(records[0], cache: nil) == .unsavedCloud(conflict: true))
        try check(first.status(records[0], cache: nil).selectable)
        try check(first.status(records[1], cache: nil).matchedURL != nil)
        try f.write(url, String(repeating: "z", count: 36000))
        let next = try DestinationSyncMatcher(folder: f.destination, recursive: true, db: f.db)
        try check(next.status(records[0], cache: nil).matchedURL != nil)
        let flat = try DestinationSyncMatcher(folder: f.destination, recursive: false, db: f.db)
        try check(flat.status(records[0], cache: nil) == .unsavedCloud(conflict: false))
    }

    static func content() throws {
        let f = try Fixture(), cache = try f.cache()
        let record = cache.binding(1, .manual)
        let nested = try f.write(f.destination.appendingPathComponent("old/renamed.txt"), "abc")
        let flat = try DestinationSyncMatcher(folder: f.destination, recursive: false, db: f.db)
        try check(flat.status(record, cache: cache) == .unsaved(conflict: false))
        for _ in 0..<2 {
            let deep = try DestinationSyncMatcher(folder: f.destination, recursive: true, db: f.db)
            try check(deep.status(record, cache: cache).matchedURL?.path == nested.path)
            try check(deep.status(record, cache: nil).matchedURL?.path == nested.path)
        }
    }

    static func name() throws {
        let f = try Fixture(), cache = try f.cache("é 设计.txt")
        let record = cache.binding(2, .snapshot)
        let path = try f.write(f.destination.appendingPathComponent("sub/e\u{301} 设计.txt"), "xyz")
        let first = try DestinationSyncMatcher(folder: f.destination, recursive: true, db: f.db)
        try check(first.status(record, cache: cache).matchedURL != nil)
        try f.write(path, "different")
        let changed = try DestinationSyncMatcher(folder: f.destination, recursive: true, db: f.db)
        try check(changed.status(record, cache: cache) == .unsaved(conflict: true))
    }

    static func independence() throws {
        let f = try Fixture(), cache = try f.cache()
        let a = try f.write(f.destination.appendingPathComponent("A/a"), "abc")
        let b = try f.write(f.destination.appendingPathComponent("B/.secret"), "abc")
        func saved(_ path: URL, _ group: UInt64) throws -> Bool {
            let m = try DestinationSyncMatcher(folder: path.deletingLastPathComponent(), recursive: true, db: f.db)
            return m.status(cache.binding(group, .snapshot), cache: cache).matchedURL != nil
        }
        try check(try saved(a, 1))
        try check(try !saved(b, 2))
        try f.manager.removeItem(at: a)
        try check(try !saved(a, 1))
        try f.manager.removeItem(at: f.destination)
        try rejects { try saved(b, 2) }
    }
}
