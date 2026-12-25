import Foundation

public enum SelfCheck {
    struct Report: Encodable {
        var profileCount = 0
        var activeProfilePrefix = ""
        var groupCount = 0
        var pinnedGroupCount = 0
        var snapshotAttachmentCount = 0
        var cacheFileCount = 0
        var indexRecordCount = 0
        let accessibilityTrusted: Bool
        let weComRunning: Bool
        var errors = [String]()
        var fatal = false
    }

    // Never pass an underlying filesystem error to stdout. It can include private paths.
    static func inspect(_ locator: WeComPathLocator, permission: PermissionStatus) -> Report {
        var report = Report(accessibilityTrusted: permission.trusted, weComRunning: permission.running)
        guard let profiles = try? locator.discover(), let profile = profiles.first else {
            report.errors.append("未找到可读的企微账号，请检查登录状态和容器权限。")
            report.fatal = true
            return report
        }
        report.profileCount = profiles.count
        let id = profile.lastPathComponent
        report.activeProfilePrefix = String(id.dropLast().prefix(4).prefix { $0.isASCII && ($0.isLetter || $0.isNumber) })
        do {
            let groups = try locator.snapshot(profile)
            report.groupCount = groups.count
            report.pinnedGroupCount = groups.filter(\.isPinned).count
            report.snapshotAttachmentCount = groups.compactMap(\.attachment).count
        } catch {
            report.errors.append("会话快照读取或解析失败。")
            report.fatal = true
        }
        var index = [String: String]()
        do {
            index = try LocalStorageIndexReader.readChecked(locator.index, profile: id)
            report.indexRecordCount = index.count
        } catch {
            report.errors.append("企微文件索引不可用。")
        }
        do {
            let db = try AppDatabase.inMemory()
            report.cacheFileCount = try CacheFilesScanner.scan(profile: profile, indexURL: locator.index,
                                                               db: db, preloadedIndex: index).count
        } catch {
            report.errors.append("企微文件缓存扫描失败。")
            report.fatal = true
        }
        return report
    }

    public static func run() -> Int32 {
        let report = inspect(.standard, permission: WeComAccessibilityObserver.permission())
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(report) else {
            print(#"{"errors":["无法生成诊断结果。"]}"#)
            return 1
        }
        print(String(decoding: data, as: UTF8.self))
        return report.fatal ? 1 : 0
    }
}
