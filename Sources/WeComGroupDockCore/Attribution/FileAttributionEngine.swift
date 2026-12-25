import Foundation

struct FileAttributionEngine {
    private struct NameSize: Hashable {
        let name: String
        let size: Int64
    }
    let files: [HistoricalCacheFile]
    private let digests: [String: [HistoricalCacheFile]]
    private let names: [NameSize: [HistoricalCacheFile]]

    init(_ files: [HistoricalCacheFile]) {
        self.files = files
        digests = Dictionary(grouping: files, by: \.md5)
        names = Dictionary(grouping: files) { NameSize(name: $0.name, size: $0.size) }
    }

    func match(_ record: BindingRecord) -> HistoricalCacheFile? {
        if record.isCloudOnly { return nil }
        let candidates = digests[record.id.md5] ?? []
        return candidates.first { $0.name == record.id.name } ?? candidates.first
            ?? (record.source == .snapshot ? names[NameSize(name: record.id.name.normalized, size: record.size)]?.first : nil)
    }


    func learn(profile: String, db: AppDatabase, groups: [GroupChat]) throws -> [BindingRecord] {
        for record in groups.compactMap(\.attachment) { try db.bind(record, profile: profile) }
        let records = try db.records(profile).filter { !$0.removed }
        var result = [BindingRecord]()
        for (id, group) in Dictionary(grouping: records, by: \.id.group) {
            let local = group.filter { !$0.isCloudOnly }
            let remote = group.filter(\.isCloudOnly)
            let used = Set(local.compactMap { match($0)?.url })
            var snapshots = local.filter { $0.source == .snapshot }
            // A snapshot carries a precise digest even before the cache file has landed.
            let remaining = remote.filter { cloud in
                guard let index = snapshots.firstIndex(where: {
                    $0.id.name == cloud.id.name && (cloud.sizeRange?.contains($0.size) ?? false)
                }) else { return true }
                snapshots.remove(at: index)
                return false
            }
            result += local
            guard !remaining.isEmpty else { continue }
            let needed = Set(remaining.map { $0.id.name.lowercased() })
            let candidates = files.filter { !used.contains($0.url) && needed.contains($0.name.lowercased()) }
            guard !candidates.isEmpty else {
                result += remaining
                continue
            }
            let matches = CrawledFileMatcher.match(groupId: id, entries: remaining.compactMap(\.entry), cache: candidates)
            let byKey = Dictionary(grouping: matches) { $0.entry?.key }
            for original in remaining {
                guard let matched = byKey[original.entry?.key]?.first, let file = match(matched) else {
                    result.append(original)
                    continue
                }
                try db.resolveCloud(original, file: file, profile: profile)
                result.append(matched)
            }
        }
        return result
    }
}
