import Foundation

struct DestinationSyncMatcher {
    private let db: AppDatabase
    private var hashedSizes = Set<Int64>()
    private var byDigest = [String: [URL]]()
    private var byName = [String: [DiskEntry]]()

    init(folder: URL, recursive: Bool, db: AppDatabase, sizes: Set<Int64>? = nil) throws {
        self.db = db
        for entry in try DiskEntry.list(folder, recursive: recursive) {
            byName[entry.url.lastPathComponent.normalized, default: []].append(entry)
            // Different sizes cannot be exact copies. Avoid hashing unrelated large files.
            if let sizes, !sizes.contains(entry.size) { continue }
            if let digest = try? db.hash(entry.url, date: entry.date, size: entry.size) {
                hashedSizes.insert(entry.size)
                byDigest[digest, default: []].append(entry.url)
            }
        }
    }

    func status(_ record: BindingRecord, cache: HistoricalCacheFile?) -> SyncStatus {
        guard let cache else {
            if let copies = byDigest[record.id.md5] { return .saved(copies) }
            let same = byName[record.id.name.normalized] ?? []
            let range = record.sizeRange
            let copies = same.filter { range?.contains($0.size) ?? (record.isCloudOnly || $0.size == record.size) }.map(\.url)
            return copies.isEmpty ? .unsavedCloud(conflict: !same.isEmpty) : .saved(copies)
        }
        if cache.size == record.size, let copies = byDigest[record.id.md5] ?? byDigest[cache.md5] { return .saved(copies) }
        let sameName = byName[record.id.name.normalized] ?? []
        let copies = sameName.filter { $0.size == cache.size }.map(\.url)
        if !copies.isEmpty { return .saved(copies) }
        // Renamed copies of edited files will not match the historical directory hash.
        if hashedSizes.contains(cache.size),
           let live = try? db.hash(cache.url, date: cache.date, size: cache.size),
           let matches = byDigest[live] { return .saved(matches) }
        return .unsaved(conflict: !sameName.isEmpty)
    }
}
