import Foundation
import SQLite3
@testable import WeComGroupDockCore

enum CacheTests {
    static func retry() throws {
        let f = try Fixture()
        let file = try f.cache()
        var attempts = 0
        let rows = try CacheFilesScanner.entries(f.profile) { root in
            attempts += 1
            if attempts == 1 { throw DockError("temporary read failure") }
            return try DiskEntry.list(root, recursive: true)
        }
        try check(attempts == 2 && rows.first?.url.path == file.url.path)
        attempts = 0
        try rejects {
            try CacheFilesScanner.entries(f.profile) { _ in
                attempts += 1
                throw DockError("persistent read failure")
            }
        }
        try check(attempts == 3)
    }

    static func diagnostic() throws {
        let f = try Fixture()
        let snapshot = f.profile.appendingPathComponent("conv_snapshot")
        let secret = "Private-document.pdf"
        try SnapshotTests.frame(SnapshotTests.chat(1, pinned: true, name: secret) + SnapshotTests.chat(2, 0))
            .write(to: snapshot)
        _ = try f.cache(secret)
        _ = try f.cache("~$Private.pptx")
        var db: OpaquePointer?
        try check(sqlite3_open(f.locator.index.path, &db) == SQLITE_OK)
        let sql = """
            CREATE TABLE MD5Record(md5 TEXT PRIMARY KEY,rel_path TEXT,size INTEGER);
            INSERT INTO MD5Record VALUES ('900150983cd24fb0d6963f7d28e17f72','Profiles/42/Caches/Files/other',3);
            """
        try check(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
        sqlite3_close(db)
        let before = try f.manager.subpathsOfDirectory(atPath: f.root.path).sorted()
        let data = try Data(contentsOf: f.locator.index)
        let report = SelfCheck.inspect(f.locator, permission: PermissionStatus(trusted: false, running: true))
        try check(report.errors.isEmpty && !report.fatal && !report.accessibilityTrusted && report.weComRunning)
        try check(report.profileCount == 1 && report.activeProfilePrefix == "4")
        try check(report.groupCount == 1 && report.pinnedGroupCount == 1 && report.snapshotAttachmentCount == 1)
        try check(report.cacheFileCount == 1 && report.indexRecordCount == 1)
        let json = String(decoding: try JSONEncoder().encode(report), as: UTF8.self)
        try check(!json.contains(secret) && !json.contains("设计组") && !json.contains(f.root.path))
        try check(try data == Data(contentsOf: f.locator.index))
        try check(try before == f.manager.subpathsOfDirectory(atPath: f.root.path).sorted())
        try f.write(snapshot, "invalid")
        let failure = SelfCheck.inspect(f.locator, permission: PermissionStatus())
        try check(failure.fatal && !failure.errors.isEmpty && failure.errors.allSatisfy { !$0.contains("/") })
    }

    static func temporaryFiles() throws {
        let f = try Fixture()
        let directory = f.profile.appendingPathComponent("Caches/Files/2026-12/\(String(repeating: "a", count: 32))")
        for name in ["~$Document.pptx", "~$Notes.docx", "tHuMbS.Db", "DESKTOP.ini", "Document.pptx"] {
            try f.write(directory.appendingPathComponent(name), "abc")
            try f.write(f.destination.appendingPathComponent(name), "abc")
        }
        let files = try CacheFilesScanner.scan(profile: f.profile, indexURL: f.locator.index, db: f.db)
        try check(files.map(\.name) == ["Document.pptx"])
        try check(try DiskEntry.list(f.destination, recursive: true).map(\.url.lastPathComponent) == ["Document.pptx"])
    }
    static func events() throws {
        let f = try Fixture()
        let files = f.profile.appendingPathComponent("Caches/Files")
        try f.manager.createDirectory(at: files, withIntermediateDirectories: true)
        var received = 0
        let watcher = WeComRealtimeWatcher(ignoreOwnChanges: false) { received += 1 }
        try check(watcher.watch([f.locator.documents, f.profile, files, f.destination], documents: f.locator.documents))
        try withExtendedLifetime(watcher) {
            for path in [f.profile.appendingPathComponent("conv_snapshot"), files.appendingPathComponent("test.txt"),
                         f.locator.index, f.destination.appendingPathComponent("copy.txt")] {
                let start = Date(), before = received
                try f.write(path, "fixture")
                while received == before && Date().timeIntervalSince(start) < 5 {
                    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
                }
                try check(received > before)
                try check(Date().timeIntervalSince(start) >= 0.25)
            }
        }
    }

    static func profiles() throws {
        let f = try Fixture()
        try rejects { try f.locator.discover() }
        let old = try f.write(f.profile.appendingPathComponent("conv_snapshot"), "old")
        try f.manager.setAttributes([.modificationDate: Date(timeIntervalSince1970: 5)], ofItemAtPath: old.path)
        try f.manager.createDirectory(at: f.locator.profiles.appendingPathComponent("7/Caches/Files"), withIntermediateDirectories: true)
        try check(try f.locator.discover().map(\.lastPathComponent) == ["7", "42"])
    }
    static func cache() throws {
        let f = try Fixture()
        let hash = String(repeating: "A", count: 32)
        for name in [".DS_Store", "._ignored", "x.part", "x.tmp", "x.wxworkdownload", "a.txt"] {
            try f.write(f.profile.appendingPathComponent("Caches/Files/2026-12/\(hash)/\(name)"), "abc")
        }
        let fallback = try f.cache()
        let indexed = try f.cache("index.txt")
        try f.write(f.profile.appendingPathComponent("Caches/Images/hidden.jpg"), "img")
        try f.manager.createSymbolicLink(at: indexed.url.deletingLastPathComponent().appendingPathComponent("alias"),
                                         withDestinationURL: indexed.url)
        var db: OpaquePointer?
        try check(sqlite3_open(f.locator.index.path, &db) == SQLITE_OK)
        try check(sqlite3_exec(db, "CREATE TABLE MD5Record(md5 TEXT PRIMARY KEY,rel_path TEXT,size INTEGER)", nil,nil,nil) == SQLITE_OK)
        for (i, part) in ["42/Caches/Files","42/Caches/Images","42/Caches/Videos","42/Caches/Voices",
                          "42/Caches/Emotions","43/Caches/Files"].enumerated() {
            let sql = "INSERT INTO MD5Record VALUES ('\(String(repeating: String(i), count: 32))','Profiles/\(part)/2026-12/blob/index.txt',3)"
            try check(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
        }
        sqlite3_close(db)
        let before = try Data(contentsOf: f.locator.index)
        let index = LocalStorageIndexReader.read(f.locator.index, profile: "42")
        try check(index.count == 1 && index.values.first == String(repeating: "0", count: 32))
        let files = try CacheFilesScanner.scan(profile: f.profile, indexURL: f.locator.index, db: f.db)
        try check(files.count == 3)
        try check(Set(files.map(\.md5)) == [hash.lowercased(), fallback.md5, String(repeating: "0", count: 32)])
        try check(try Data(contentsOf: f.locator.index) == before)
        try check(try !f.manager.contentsOfDirectory(atPath: f.locator.documents.path).contains { $0.hasSuffix("-shm") })
    }
}
