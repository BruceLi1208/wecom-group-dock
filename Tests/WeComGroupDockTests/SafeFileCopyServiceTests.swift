import Foundation
@testable import WeComGroupDockCore

enum CopyTests {
    static func policies() throws {
        let f = try Fixture(), file = try f.cache()
        let copier = SafeFileCopyService(container: f.locator.container)
        let target = try f.write(f.destination.appendingPathComponent("测试.pdf"), "old")
        let original = try Data(contentsOf: file.url)
        for number in 2...3 {
            let copy = try copier.copy(file, as: "测试.pdf", to: f.destination, policy: .rename)
            try check(copy?.lastPathComponent == "测试 (\(number)).pdf")
            try check(try Data(contentsOf: copy ?? target) == original)
        }
        try check(try copier.copy(file, as: "测试.pdf", to: f.destination, policy: .skip) == nil)
        try check(try String(contentsOf: target) == "old")
        try check(try copier.copy(file, as: "测试.pdf", to: f.destination, policy: .overwrite) != nil)
        try check(try Data(contentsOf: target) == original)
        try check(try Data(contentsOf: file.url) == original)
    }
    static func integrity() throws {
        let f = try Fixture(), file = try f.cache()
        for text in ["changed", "xyz"] {
            let copier = SafeFileCopyService(container: f.locator.container) { source, staged in
                try f.manager.copyItem(at: source, to: staged)
                try f.write(staged, text)
            }
            try rejects { try copier.copy(file, as: file.name, to: f.destination, policy: .rename) }
            try check(try f.manager.contentsOfDirectory(atPath: f.destination.path).isEmpty)
        }
    }
    static func edited() throws {
        let f = try Fixture()
        let hash = "900150983cd24fb0d6963f7d28e17f72"
        let source = try f.write(f.profile.appendingPathComponent("Caches/Files/2026-12/\(hash)/Notes.pdf"), "abc")
        func scan() throws -> HistoricalCacheFile {
            guard let file = try CacheFilesScanner.scan(profile: f.profile, indexURL: f.locator.index, db: f.db).first
                else { throw FailedCheck("Missing edited cache file") }
            return file
        }
        let original = try scan()
        let copier = SafeFileCopyService(container: f.locator.container)
        for text in ["xyz", "annotated document"] {
            try f.write(source, text)
            guard let copy = try copier.copy(original, as: "Renamed.pdf", to: f.destination, policy: .overwrite)
                else { throw FailedCheck("Edited file was skipped") }
            try check(try Data(contentsOf: copy) == Data(text.utf8))
            try check(try FileDigest.md5(source) == FileDigest.md5(copy))
            let matcher = try DestinationSyncMatcher(folder: f.destination, recursive: true, db: f.db)
            try check(try matcher.status(original.binding(3, .snapshot), cache: scan()).matchedURL != nil)
        }
    }
    static func boundaries() throws {
        let f = try Fixture(), file = try f.cache()
        let copier = SafeFileCopyService(container: f.locator.container)
        let link = f.destination.appendingPathComponent("alias")
        try f.manager.createSymbolicLink(at: link, withDestinationURL: f.profile)
        for path in [f.profile, f.root, link] {
            try rejects { try copier.copy(file, as: file.name, to: path, policy: .overwrite) }
        }
        for name in ["../escape", ".hidden", ".", "", "bad\0suffix"] {
            try rejects { try copier.copy(file, as: name, to: f.destination, policy: .rename) }
        }
        let image = try f.write(f.profile.appendingPathComponent("Caches/Images/outside"), "abc")
        let invalid = HistoricalCacheFile(url: image, md5: file.md5, size: file.size, date: file.date, month: file.month)
        try rejects { try copier.copy(invalid, as: file.name, to: f.destination, policy: .rename) }
    }
}
