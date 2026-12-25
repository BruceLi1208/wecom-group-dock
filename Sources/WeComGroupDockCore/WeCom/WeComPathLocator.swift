import Foundation

struct WeComPathLocator {
    static var standard: Self {
        Self(documents: FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Containers/com.tencent.WeWorkMac/Data/Documents"))
    }

    let documents: URL
    var container: URL { documents.deletingLastPathComponent().deletingLastPathComponent() }
    var index: URL { documents.appendingPathComponent("local_storage_index.db") }
    var profiles: URL { documents.appendingPathComponent("Profiles") }

    func discover() throws -> [URL] {
        let children: [URL]
        do {
            children = try FileManager.default.contentsOfDirectory(at: profiles, includingPropertiesForKeys: nil,
                                                                   options: .skipsHiddenFiles)
        } catch {
            if (error as NSError).code == NSFileReadNoSuchFileError {
                throw DockError("未找到企业微信数据。请安装并登录 Mac 版企业微信，再点重试。")
            }
            throw DockError("无法读取企微容器。请在系统设置的「隐私与安全性」中允许访问其他应用数据或授予完全磁盘访问权限，然后重试。")
        }
        var candidates = [(URL, Date)]()
        for child in children where child.isPlainDirectory {
            let dates = ["conv_snapshot", "Caches/Files"].compactMap { name -> Date? in
                let url = child.appendingPathComponent(name)
                guard url.inside(child), let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isSymbolicLinkKey]),
                      values.isSymbolicLink == false else { return nil }
                return values.contentModificationDate
            }
            if let latest = dates.max() { candidates.append((child, latest)) }
        }
        guard !candidates.isEmpty else { throw DockError("未找到可读的企微账号，请登录并检查应用数据权限。") }
        return candidates.sorted { $0.1 > $1.1 }.map(\.0)
    }

    func snapshot(_ profile: URL) throws -> [GroupChat] {
        let url = profile.appendingPathComponent("conv_snapshot")
        for attempt in 0..<3 {
            if url.isPlainFile, let data = try? Data(contentsOf: url), let groups = try? ConvSnapshotParser.parse(data) {
                return groups
            }
            if attempt < 2 { Thread.sleep(forTimeInterval: 0.12) }
        }
        throw DockError("暂时无法读取会话快照，请打开企微群聊、检查应用数据权限后重试。")
    }
}

extension URL {
    var isPlainDirectory: Bool {
        guard let values = try? resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]) else { return false }
        return values.isDirectory == true && values.isSymbolicLink == false
    }
    var isPlainFile: Bool {
        guard let values = try? resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]) else { return false }
        return values.isRegularFile == true && values.isSymbolicLink == false
    }
    var canonicalPath: String { resolvingSymlinksInPath().standardizedFileURL.path.normalized.lowercased() }
    func inside(_ root: URL) -> Bool {
        let base = root.canonicalPath, path = canonicalPath
        return base == "/" || path == base || path.hasPrefix(base + "/")
    }
}
