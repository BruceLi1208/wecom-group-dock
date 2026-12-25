import Foundation
import CryptoKit

enum FileDigest {
    static func md5(_ url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = Insecure.MD5()
        while let bytes = try handle.read(upToCount: 1024 * 1024), !bytes.isEmpty {
            hash.update(data: bytes)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

struct DiskEntry {
    let url: URL
    let size: Int64
    let date: Date

    static func list(_ root: URL, recursive: Bool) throws -> [DiskEntry] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
        var options: FileManager.DirectoryEnumerationOptions = [.skipsHiddenFiles]
        if !recursive { options.insert(.skipsSubdirectoryDescendants) }
        var failed = false
        guard root.isPlainDirectory, let items = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: Array(keys), options: options,
            errorHandler: { _, _ in failed = true; return true }) else { throw DockError("无法打开文件夹。") }
        var entries = [DiskEntry]()
        for case let url as URL in items {
            let name = url.lastPathComponent.lowercased()
            guard !name.hasPrefix("~$"), name != "thumbs.db", name != "desktop.ini" else { continue }
            guard let values = try? url.resourceValues(forKeys: keys), values.isSymbolicLink == false,
                  values.isRegularFile == true, let size = values.fileSize, let date = values.contentModificationDate else { continue }
            entries.append(DiskEntry(url: url, size: Int64(size), date: date))
        }
        if failed { throw DockError("部分文件夹不可读，请检查访问权限。") }
        return entries
    }
}

enum CacheFilesScanner {
    // An in-flight download can rename a cache directory during enumeration.
    // Discard the incomplete pass and propagate persistent failures.
    static func entries(_ root: URL, enumerate: (URL) throws -> [DiskEntry] = {
        try DiskEntry.list($0, recursive: true)
    }) throws -> [DiskEntry] {
        for delay in [0.12, 0.28] {
            do { return try enumerate(root) }
            catch { Thread.sleep(forTimeInterval: delay) }
        }
        return try enumerate(root)
    }

    static func scan(profile: URL, indexURL: URL, db: AppDatabase,
                     preloadedIndex: [String: String]? = nil) throws -> [HistoricalCacheFile] {
        let root = profile.appendingPathComponent("Caches/Files")
        guard root.inside(profile), root.isPlainDirectory,
              root.deletingLastPathComponent().isPlainDirectory else { return [] }
        var index = preloadedIndex
        var files = [HistoricalCacheFile]()
        for entry in try entries(root) {
            let url = entry.url
            guard !["wxworkdownload", "tmp", "part"].contains(url.pathExtension.lowercased()) else { continue }
            let relative = url.pathComponents.dropFirst(root.pathComponents.count)
            var digest = url.deletingLastPathComponent().lastPathComponent.lowercased()
            if !digest.isMD5 {
                if index == nil { index = LocalStorageIndexReader.read(indexURL, profile: profile.lastPathComponent) }
                if let value = index?[relative.joined(separator: "/").normalized] { digest = value }
                else if let value = try? db.hash(url, date: entry.date, size: entry.size) { digest = value }
                else { continue }
            }
            files.append(HistoricalCacheFile(url: url, md5: digest, size: entry.size, date: entry.date,
                                             month: relative.first ?? "其他"))
        }
        return files.sorted { $0.date > $1.date }
    }
}
