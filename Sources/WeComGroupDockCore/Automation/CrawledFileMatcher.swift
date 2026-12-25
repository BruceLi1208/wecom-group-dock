import Foundation
import CryptoKit

struct CrawledFileEntry: Hashable, Codable {
    var filename: String
    var sizeText = ""
    var timeText = ""
    var sender = ""
    var isWeDrive = false
    var sizeRange: FileSizeRange? { FileSizeParser.parse(sizeText) }
    var key: [String] { [filename.normalized, sizeText, timeText, sender] }

    func date(now: Date) -> Date? {
        guard !timeText.isEmpty else { return nil }
        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.defaultDate = now
        for format in ["yyyy-MM-dd HH:mm", "yyyy-MM-dd", "yyyy/MM/dd", "MMM d h:mm a", "M/d", "M月d日 HH:mm"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: timeText) {
                if !format.contains("yyyy"), date.timeIntervalSince(now) > 86400 {
                    return calendar.date(byAdding: .year, value: -1, to: date)
                }
                return date
            }
        }
        if timeText.lowercased().hasPrefix("yesterday") || timeText.hasPrefix("昨天") {
            return calendar.date(byAdding: .day, value: -1, to: now)
        }
        if let day = formatter.weekdaySymbols.firstIndex(where: { timeText.hasPrefix($0) }) {
            var parts = DateComponents()
            parts.weekday = day + 1
            formatter.dateFormat = "h:mm a"
            if let time = formatter.date(from: String(timeText.drop(while: { !$0.isNumber }))) {
                parts.hour = calendar.component(.hour, from: time)
                parts.minute = calendar.component(.minute, from: time)
            }
            return calendar.nextDate(after: now, matching: parts, matchingPolicy: .nextTime, direction: .backward)
        }
        return nil
    }
}

enum CrawledFileMatcher {
    static func match(groupId: UInt64, entries: [CrawledFileEntry], cache: [HistoricalCacheFile],
                      now: Date = Date()) -> [BindingRecord] {
        var seen = Set<[String]>()
        let unique = entries.filter { $0.filename.safeName && seen.insert($0.key).inserted }
        let dates = unique.map { $0.date(now: now) }
        let index = Dictionary(grouping: cache) { $0.name.lowercased() }
        struct Candidate {
            let index: Int
            let file: HistoricalCacheFile
            let score: Double
        }
        var candidates = [Candidate]()
        for (i, entry) in unique.enumerated() {
            let possible = index[entry.filename.normalized.lowercased()] ?? []
            let exact = possible.filter { $0.name == entry.filename.normalized }
            let range = entry.sizeRange
            for file in exact.isEmpty ? possible : exact {
                if let range, !range.contains(file.size) { continue }
                let delta = range.map { bounds in
                    min(abs(Double(file.size - bounds.estimate)), abs(Double(file.size - bounds.decimalEstimate)))
                        / Double(max(1, bounds.estimate))
                } ?? 0
                let days = dates[i].map { abs(file.date.timeIntervalSince($0)) / 86400 } ?? 0
                candidates.append(Candidate(index: i, file: file, score: delta + min(0.01, days * 0.001)
                    + (range == nil ? 1 : 0) + (exact.isEmpty ? 2 : 0)))
            }
        }
        var mapping = [Int: HistoricalCacheFile](), used = Set<String>()
        for candidate in candidates.sorted(by: { $0.score < $1.score }) where mapping[candidate.index] == nil {
            let file = candidate.file
            if used.insert(file.md5 + file.name).inserted { mapping[candidate.index] = file }
        }
        return unique.enumerated().map { i, entry in
            let file = mapping[i]
            let data = Data(([String(groupId)] + entry.key).map { "\($0.utf8.count):\($0)" }.joined().utf8)
            let digest = file?.md5 ?? "cloud:" + SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            let id = FileID(group: groupId, md5: digest, name: entry.filename.normalized)
            return BindingRecord(id: id, size: file?.size ?? entry.sizeRange?.estimate ?? 0,
                                 timestamp: dates[i] ?? file?.date ?? now.addingTimeInterval(-Double(i)),
                                 source: .autoCrawl, entry: entry)
        }
    }
}
