import Foundation
import SQLite3

// Owned by the serial scan worker. Group IDs use text to preserve unsigned 64-bit values.
final class AppDatabase {
    private let handle: OpaquePointer
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    convenience init(url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try self.init(path: url.path)
    }

    static func inMemory() throws -> AppDatabase { try AppDatabase(path: ":memory:") }

    private init(path: String) throws {
        var connection: OpaquePointer?
        guard sqlite3_open_v2(path, &connection, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE, nil) == SQLITE_OK,
              let connection else {
            sqlite3_close(connection)
            throw DockError("无法打开应用索引，请检查应用支持目录权限。")
        }
        handle = connection
        sqlite3_busy_timeout(handle, 2000)
        if path == ":memory:" { try run("PRAGMA temp_store=MEMORY") }
        else { try run("PRAGMA journal_mode=WAL") }
        try run("CREATE TABLE IF NOT EXISTS preferences (key TEXT PRIMARY KEY, value TEXT NOT NULL)")
        try run("""
            CREATE TABLE IF NOT EXISTS bindings (
                profile TEXT, groupID TEXT, md5 TEXT, name TEXT, value TEXT NOT NULL,
                PRIMARY KEY(profile, groupID, md5, name))
            """)
        try run("""
            CREATE TABLE IF NOT EXISTS group_crawl_state (
                profile TEXT, groupID TEXT, lastCrawledAt REAL, fileCount INTEGER, source TEXT,
                PRIMARY KEY(profile, groupID))
            """)
        try run("CREATE TABLE IF NOT EXISTS hashes (path TEXT PRIMARY KEY, stamp TEXT, size TEXT, md5 TEXT)")
        try run("""
            CREATE TABLE IF NOT EXISTS copy_history (
                profile TEXT, groupID TEXT, md5 TEXT, name TEXT, destination TEXT, result TEXT,
                created TEXT DEFAULT CURRENT_TIMESTAMP)
            """)
    }

    deinit { sqlite3_close(handle) }

    private func failure() -> DockError {
        DockError("应用索引读写失败（错误码 \(sqlite3_errcode(handle))），请检查磁盘空间和权限。")
    }

    func run(_ sql: String, _ values: [String] = [], row: ((OpaquePointer) throws -> Void)? = nil) throws {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { throw failure() }
        defer { sqlite3_finalize(stmt) }
        for (i, value) in values.enumerated() {
            guard sqlite3_bind_text(stmt, Int32(i + 1), value, -1,
                                   unsafeBitCast(-1, to: sqlite3_destructor_type.self)) == SQLITE_OK else { throw failure() }
        }
        while true {
            switch sqlite3_step(stmt) {
            case SQLITE_ROW: try row?(stmt)
            case SQLITE_DONE: return
            default: throw failure()
            }
        }
    }

    func transaction<T>(_ operation: () throws -> T) throws -> T {
        try run("BEGIN IMMEDIATE")
        do {
            let result = try operation()
            try run("COMMIT")
            return result
        } catch {
            try? run("ROLLBACK")
            throw error
        }
    }

    private func json<T: Encodable>(_ value: T) throws -> String {
        String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    func put<T: Encodable>(_ value: T, key: String) throws {
        try run("INSERT OR REPLACE INTO preferences VALUES (?,?)", [key, try json(value)])
    }

    func get<T: Decodable>(_ key: String, fallback: T) throws -> T {
        var value = fallback
        try run("SELECT value FROM preferences WHERE key=?", [key]) { stmt in
            value = try self.decoder.decode(T.self, from: Data(column(stmt).utf8))
        }
        return value
    }

    func bind(_ record: BindingRecord, profile: String, replace: Bool = false) throws {
        let id = record.id
        let mode = replace ? "REPLACE" : "IGNORE"
        try run("INSERT OR \(mode) INTO bindings VALUES (?,?,?,?,?)",
                [profile, String(id.group), id.md5, id.name.normalized, try json(record)])
    }

    func records(_ profile: String) throws -> [BindingRecord] {
        var result = [BindingRecord]()
        try run("SELECT value FROM bindings WHERE profile=?", [profile]) { stmt in
            result.append(try self.decoder.decode(BindingRecord.self, from: Data(column(stmt).utf8)))
        }
        return result
    }

    func crawlState(profile: String, groupId: UInt64) throws -> GroupCrawlState? {
        var result: GroupCrawlState?
        try run("SELECT lastCrawledAt,fileCount,source FROM group_crawl_state WHERE profile=? AND groupID=?",
                [profile, String(groupId)]) { stmt in
            result = GroupCrawlState(lastCrawledAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 0)),
                                     fileCount: Int(sqlite3_column_int64(stmt, 1)),
                                     source: AttributionSource(rawValue: column(stmt, 2)) ?? .autoCrawl)
        }
        return result
    }

    func replaceCrawledBindings(profile: String, groupId: UInt64, records: [BindingRecord], complete: Bool = true) throws {
        guard records.allSatisfy({ $0.id.group == groupId }) else { throw DockError("群聊记录不一致。") }
        try transaction {
            let key = [profile, String(groupId)]
            if complete {
                let snapshots = try self.records(profile).filter { $0.id.group == groupId && $0.source == .snapshot }
                try run("DELETE FROM bindings WHERE profile=? AND groupID=?", key)
                for snapshot in snapshots where !records.contains(where: { $0.id == snapshot.id }) {
                    try bind(snapshot, profile: profile)
                }
                try run("INSERT OR REPLACE INTO group_crawl_state VALUES (?,?,?,?,?)",
                        key + [String(Date().timeIntervalSince1970), String(records.count), AttributionSource.autoCrawl.rawValue])
            }
            for record in records { try bind(record, profile: profile, replace: true) }
        }
    }

    func resolveCloud(_ record: BindingRecord, file: HistoricalCacheFile, profile: String) throws {
        guard record.isCloudOnly else { return }
        let id = FileID(group: record.id.group, md5: file.md5, name: record.id.name)
        try run("DELETE FROM bindings WHERE profile=? AND groupID=? AND md5=? AND name=?",
                [profile, String(record.id.group), record.id.md5, record.id.name])
        try bind(BindingRecord(id: id, size: file.size, timestamp: record.timestamp,
                               source: record.source, entry: record.entry), profile: profile, replace: true)
    }

    func hash(_ url: URL, date: Date, size: Int64) throws -> String {
        let values = [url.path.normalized, String(date.timeIntervalSince1970.bitPattern), String(size)]
        var digest: String?
        try run("SELECT md5 FROM hashes WHERE path=? AND stamp=? AND size=?", values) { digest = column($0) }
        if let digest { return digest }
        let fresh = try FileDigest.md5(url)
        try run("INSERT OR REPLACE INTO hashes VALUES (?,?,?,?)", values + [fresh])
        return fresh
    }

    func log(_ id: FileID, profile: String, path: String, result: String) throws {
        try run("INSERT INTO copy_history(profile,groupID,md5,name,destination,result) VALUES (?,?,?,?,?,?)",
                [profile, String(id.group), id.md5, id.name, path, result])
    }
}

func column(_ stmt: OpaquePointer, _ index: Int32 = 0) -> String {
    guard let value = sqlite3_column_text(stmt, index) else { return "" }
    return String(cString: value)
}
