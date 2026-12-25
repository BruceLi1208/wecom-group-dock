import Foundation

struct MessageRow {
    var texts: [String] = []
    var images: [String] = []
    var sender = ""

    var dateLabel: String? {
        texts.first {
            $0.range(of: #"(?i)^(?:(?:today|yesterday|今天|昨天|前天|星期[一二三四五六日天]|周[一二三四五六日天]|(?:mon|tues|wednes|thurs|fri|satur|sun)day)(?:\s+.*)?|[a-z]{3,9}\s+\d{1,2}(?:\s+.*)?|\d{1,4}[-/月]\d{1,2}(?:[-/]\d{1,2}|日)?(?:\s+.*)?|(?:上午|下午)?\s*\d{1,2}:\d\d(?:\s*[ap]m)?)$"#,
                     options: .regularExpression) != nil
        }
    }

    func file(inheriting date: String) -> CrawledFileEntry? {
        let marked = images.contains {
            $0.range(of: #"(?i)(?:\bfile(?:\s|$)|文件)"#, options: .regularExpression) != nil
        }
        let size = texts.first(where: FileSizeParser.isFormattedSize) ?? ""
        guard marked || !size.isEmpty else { return nil }
        let timestamp = dateLabel
        let candidates = texts.filter {
            $0 != timestamp && $0 != size && $0.lowercased() != "wedrive" && $0 != "微盘"
                && $0.safeName && !$0.hasPrefix(".") && !$0.hasPrefix("~$") && !$0.contains("\n")
        }
        let filename = candidates.first {
            $0.range(of: #"\.[\p{L}\d]{1,14}$"#, options: .regularExpression) != nil
        } ?? (marked ? candidates.first : nil)
        guard let filename else { return nil }
        let drive = (texts + images).contains { $0.localizedCaseInsensitiveContains("wedrive") || $0.contains("微盘") }
        return CrawledFileEntry(filename: filename.normalized, sizeText: size, timeText: timestamp ?? date,
                                sender: sender, isWeDrive: drive)
    }
}

struct MessageFrame {
    var rows: [MessageRow]
    var position: Double?
    var topRowSignature: String
}

protocol WeComAXBackend: AnyObject {
    func connect() throws
    func visibleConversations() throws -> [String]
    func totalConversationCount() -> Int?
    func scrollConversations(_ position: Double) throws
    func selectConversation(_ row: Int) throws
    func header() throws -> String?
    func scrollMessages(_ position: Double) throws
    func messages() throws -> MessageFrame
    func pressFile(_ row: Int) throws
    func clickFile(_ row: Int) throws
    func restoreFocus()
}

extension WeComAXBackend {
    func totalConversationCount() -> Int? { nil }
}

final class CrawlCancellation {
    private let lock = NSLock()
    private var cancelled = false
    private let signal = DispatchSemaphore(value: 0)

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
        signal.signal()
    }

    func check() throws {
        lock.lock()
        defer { lock.unlock() }
        if cancelled || Task.isCancelled { throw CancellationError() }
    }

    func wait(_ seconds: Double) throws {
        try check()
        _ = signal.wait(timeout: .now() + seconds)
        try check()
    }
}

public struct CrawlProgress {
    public let stage: String
    public let discoveredCount: Int
    public let pagesScanned: Int
    public let fraction: Double

    public init(stage: String, discoveredCount: Int, pagesScanned: Int, fraction: Double = 0) {
        self.stage = stage
        self.discoveredCount = discoveredCount
        self.pagesScanned = pagesScanned
        self.fraction = min(1, max(0, fraction))
    }
}
