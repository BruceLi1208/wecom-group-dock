import Foundation
@testable import WeComGroupDockCore

enum CrawledFileMatcherTests {
    static func versions() throws {
        let f = try Fixture()
        func cache(_ digest: String, _ size: Int64, _ date: String) -> HistoricalCacheFile {
            let stamp = CrawledFileEntry(filename: "", timeText: date).date(now: Date()) ?? .distantPast
            return HistoricalCacheFile(url: f.root.appendingPathComponent("\(digest)/e\u{301}.pdf"), md5: digest,
                                       size: size, date: stamp, month: "2026-12")
        }
        let a = cache("a", 36 * 1024, "2026-12-10")
        let b = cache("b", 37 * 1024, "2026-12-11")
        let c = cache("c", 36 * 1024, "2026-12-16")
        let entries = [CrawledFileEntry(filename: "é.pdf", sizeText: "36K", timeText: "2026-12-16"),
                       CrawledFileEntry(filename: "é.pdf", sizeText: "36K", timeText: "2026-12-10"),
                       CrawledFileEntry(filename: "é.pdf", sizeText: "37K", timeText: "2026-12-11")]
        let matches = CrawledFileMatcher.match(groupId: 4, entries: entries, cache: [a,b,c])
        try check(matches.map(\.id.md5) == ["c","a","b"])
        let decimal = [cache("d", 37000, "2026-12-11"), cache("e", 36000, "2026-12-11")]
        let plain = [CrawledFileEntry(filename: "é.pdf", sizeText: "36K"),
                     CrawledFileEntry(filename: "é.pdf", sizeText: "37K")]
        let assigned = CrawledFileMatcher.match(groupId: 4, entries: plain, cache: decimal)
        try check(assigned.map(\.id.md5) == ["e", "d"])
        let upper = CrawledFileEntry(filename: "É.PDF", sizeText: "36K")
        try check(CrawledFileMatcher.match(groupId: 4, entries: [upper], cache: [a]).first?.id.md5 == "a")
    }

    static func stableIDs() throws {
        let a = CrawledFileEntry(filename: "Slides (1).pptx", sizeText: "37K", timeText: "Yesterday", sender: "T")
        let b = CrawledFileEntry(filename: a.filename, sizeText: "36K", sender: "T")
        let records = CrawledFileMatcher.match(groupId: 1, entries: [a, a, b], cache: [])
        try check(records.count == 2 && records.allSatisfy(\.isCloudOnly))
        try check(records[0].id != records[1].id && records[0].entry?.sender == "T")
        try check(CrawledFileMatcher.match(groupId: 1, entries: [a], cache: []).first?.id == records[0].id)
        try check(CrawledFileMatcher.match(groupId: 2, entries: [a], cache: []).first?.id.md5 != records[0].id.md5)
    }
}
