import Foundation

struct DockError: LocalizedError {
    let errorDescription: String?
    init(_ text: String) { errorDescription = text }
}

extension String {
    var normalized: String { precomposedStringWithCanonicalMapping }
    var isMD5: Bool { utf8.count == 32 && utf8.allSatisfy(\.isHex) }
    var safeName: Bool { !isEmpty && self != "." && self != ".." && !contains("/") && !contains("\0") }
}

extension UInt8 {
    var isHex: Bool { (48...57).contains(self) || (65...70).contains(self) || (97...102).contains(self) }
}

public struct GroupChat: Identifiable, Codable {
    public let id: UInt64
    public var name: String
    public var memberCount: Int
    public var isPinned: Bool
    public var lastActiveAt: Date
    var attachment: BindingRecord?
    public var avatarURLs: [String] = []
    public var memberLabels: [String] = []
    public var groupIconURL: String?
}

extension GroupChat {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(UInt64.self, forKey: .id),
                  name: try c.decode(String.self, forKey: .name),
                  memberCount: try c.decode(Int.self, forKey: .memberCount),
                  isPinned: try c.decode(Bool.self, forKey: .isPinned),
                  lastActiveAt: try c.decode(Date.self, forKey: .lastActiveAt),
                  attachment: try c.decodeIfPresent(BindingRecord.self, forKey: .attachment),
                  avatarURLs: try c.decodeIfPresent([String].self, forKey: .avatarURLs) ?? [],
                  memberLabels: try c.decodeIfPresent([String].self, forKey: .memberLabels) ?? [],
                  groupIconURL: try c.decodeIfPresent(String.self, forKey: .groupIconURL))
    }
}

public struct GroupPreferences: Codable {
    public var path: String?
    var bookmark: Data?
    public var hidden = false
    public var recursive: Bool?
    public init() {}
}

public enum AttributionSource: String, Codable {
    case snapshot = "conv_snapshot", active = "active_window_ax"
    case autoCrawl = "auto_crawl", msgManager = "msg_manager_crawl"
    // Decode v1 rows until their group is refreshed.
    case visible = "chat_files_ax", manual = "manual_claim"
}

public struct FileID: Hashable, Codable {
    public let group: UInt64
    public let md5: String
    public let name: String
}

struct BindingRecord: Codable {
    let id: FileID
    let size: Int64
    let timestamp: Date
    let source: AttributionSource
    var removed = false
    var entry: CrawledFileEntry?
    var isCloudOnly: Bool { id.md5.hasPrefix("cloud:") }
    var sizeRange: FileSizeRange? { entry?.sizeRange }
}

public struct HistoricalCacheFile: Identifiable {
    public let url: URL
    public let md5: String
    public let size: Int64
    public let date: Date
    public let month: String
    public var id: URL { url }
    public var name: String { url.lastPathComponent.normalized }

    func binding(_ group: UInt64, _ source: AttributionSource) -> BindingRecord {
        BindingRecord(id: FileID(group: group, md5: md5, name: name), size: size, timestamp: date, source: source)
    }

}

public struct GroupCrawlState {
    public let lastCrawledAt: Date
    public let fileCount: Int
    public let source: AttributionSource
}

public enum SyncStatus: Equatable {
    case needsFolder, unavailable, unsavedCloud(conflict: Bool), saved([URL]), unsaved(conflict: Bool)
    public var selectable: Bool { matchedURL == nil }
    public var matchedURL: URL? { if case let .saved(paths) = self { return paths.first }; return nil }
}

public struct GroupFileRecord: Identifiable {
    let binding: BindingRecord
    public let cache: HistoricalCacheFile?
    public let status: SyncStatus
    public var id: FileID { binding.id }
    public var name: String { id.name }
    public var size: Int64 { cache?.size ?? binding.size }
    public var date: Date { binding.timestamp }
    public var sizeText: String? { binding.entry?.sizeText }
    public var timeText: String? { binding.entry?.timeText }
    public var sender: String? { binding.entry?.sender }
    public var isWeDrive: Bool { binding.entry?.isWeDrive == true }
    public var source: AttributionSource { binding.source }
}

public enum CopyConflictPolicy: String, CaseIterable, Codable {
    case rename = "自动重命名", overwrite = "覆盖同名文件", skip = "跳过同名文件"
}

public struct AppSettings: Codable {
    public var appearance: AppearanceMode = .system
    public var themePreset: GlassThemePreset = .system
    public var customAccentHex = "#0A84FF"
    public var translucency: GlassTranslucency = .balanced
    public var sidebarWidth = 268.0
    public var recursive = true
    public var accessibility = true
    public var follow = true
    public var policy: CopyConflictPolicy = .rename
    public var profile: String?
    private var managerPreference: Bool?
    public var keepManagerInBackground: Bool {
        get { managerPreference ?? true }
        set { managerPreference = newValue }
    }
    public init() {}
}

extension AppSettings {
    public init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        recursive = try c.decodeIfPresent(Bool.self, forKey: .recursive) ?? recursive
        accessibility = try c.decodeIfPresent(Bool.self, forKey: .accessibility) ?? accessibility
        follow = try c.decodeIfPresent(Bool.self, forKey: .follow) ?? follow
        policy = try c.decodeIfPresent(CopyConflictPolicy.self, forKey: .policy) ?? policy
        profile = try c.decodeIfPresent(String.self, forKey: .profile)
        managerPreference = try c.decodeIfPresent(Bool.self, forKey: .managerPreference)
        appearance = (try? c.decode(AppearanceMode.self, forKey: .appearance)) ?? appearance
        themePreset = (try? c.decode(GlassThemePreset.self, forKey: .themePreset)) ?? themePreset
        customAccentHex = HexColor((try? c.decode(String.self, forKey: .customAccentHex)) ?? customAccentHex).hex
        translucency = (try? c.decode(GlassTranslucency.self, forKey: .translucency)) ?? translucency
        sidebarWidth = Self.clampedWidth((try? c.decode(Double.self, forKey: .sidebarWidth)) ?? sidebarWidth)
    }
}

public struct PermissionStatus {
    public var trusted = false
    public var running = false
}

public struct GroupState: Identifiable {
    public let group: GroupChat
    public let prefs: GroupPreferences
    public let folder: URL?
    public let recursive: Bool
    public let files: [GroupFileRecord]
    public var crawlState: GroupCrawlState?
    public var id: UInt64 { group.id }
    public var pending: [GroupFileRecord] { files.filter(\.status.selectable) }
    public var unavailable: Bool { prefs.path != nil && folder == nil }
}

public enum OperationKind: Equatable { case crawlGroup, crawlPinned, save }

public struct OperationProgress: Equatable {
    public let kind: OperationKind
    public let title: String
    public let detail: String?
    public let fraction: Double
    public let isComplete: Bool

    public init(kind: OperationKind, title: String, detail: String? = nil, fraction: Double, isComplete: Bool = false) {
        self.kind = kind
        self.title = title
        self.detail = detail
        self.fraction = isComplete ? 1 : min(1, max(0, fraction))
        self.isComplete = isComplete
    }
}
