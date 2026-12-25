import Foundation

struct FileSaveBatch {
    var saved = 0
    var skipped = 0
    var errors = [String]()

    var summary: String {
        "已保存 \(saved) 个文件" + (skipped > 0 ? "，跳过 \(skipped) 个" : "")
            + (errors.first.map { "，失败 \(errors.count) 个。\($0)" } ?? "")
    }

    static func run(_ records: [GroupFileRecord], token: CrawlCancellation,
                    download: (GroupFileRecord) throws -> HistoricalCacheFile,
                    copy: (GroupFileRecord, HistoricalCacheFile) throws -> Bool,
                    progress: (_ fraction: Double, _ title: String, _ detail: String) -> Void, copied: (FileID) -> Void) throws -> Self {
        let ordered = records.filter { $0.cache != nil } + records.filter { $0.cache == nil }
        var result = Self()
        for (offset, item) in ordered.enumerated() {
            try token.check()
            let verb = item.cache == nil ? "下载中" : "保存中"
            let title = "\(verb) \(offset + 1)/\(ordered.count)"
            progress((Double(offset) + 0.15) / Double(ordered.count), title, item.name)
            do {
                let file = try item.cache ?? download(item)
                try token.check()
                if try copy(item, file) {
                    result.saved += 1
                    copied(item.id)
                } else { result.skipped += 1 }
            } catch is CancellationError { throw CancellationError() }
            catch { result.errors.append("\(item.name) · \(error.localizedDescription)") }
            progress(Double(offset + 1) / Double(ordered.count), title, item.name)
        }
        return result
    }
}
