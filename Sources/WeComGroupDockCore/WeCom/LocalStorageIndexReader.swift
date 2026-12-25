import Foundation
import SQLite3

enum LocalStorageIndexReader {
    static func read(_ url: URL, profile: String) -> [String: String] {
        (try? readChecked(url, profile: profile)) ?? [:]
    }

    static func readChecked(_ url: URL, profile: String) throws -> [String: String] {
        let unavailable = DockError("企微文件索引不可用。")
        guard url.lastPathComponent == "local_storage_index.db", url.isPlainFile else { throw unavailable }
        var db: OpaquePointer?
        // immutable prevents SQLite from creating sidecars or modifying a shared WAL index.
        let uri = url.absoluteString + "?immutable=1"
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK, let db else {
            sqlite3_close(db)
            throw unavailable
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 500)
        let sql = "SELECT md5, rel_path FROM MD5Record WHERE instr(rel_path, '/Caches/Files/') > 0"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { throw unavailable }
        defer { sqlite3_finalize(stmt) }
        var result = [String: String]()
        let prefix = "/\(profile)/Caches/Files/"
        while true {
            let status = sqlite3_step(stmt)
            if status == SQLITE_DONE { return result }
            guard status == SQLITE_ROW else { throw unavailable }
            let digest = column(stmt).lowercased()
            let path = "/" + column(stmt, 1)
            guard digest.isMD5, let range = path.range(of: prefix),
                  !path.split(separator: "/").contains("..") else { continue }
            result[String(path[range.upperBound...]).normalized] = digest
        }
    }
}
