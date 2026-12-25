import Foundation
import Darwin

struct SafeFileCopyService {
    let container: URL
    var stageCopy: (URL, URL) throws -> Void = FileManager.default.copyItem(at:to:)

    func validate(_ folder: URL) throws {
        guard folder.isFileURL, folder.isPlainDirectory, !folder.inside(container), !container.inside(folder),
              (try? folder.resourceValues(forKeys: [.volumeIsLocalKey]).volumeIsLocal) == true,
              FileManager.default.isWritableFile(atPath: folder.path) else {
            throw DockError("请选择企微容器之外可读写的本地文件夹。")
        }
    }

    func copy(_ file: HistoricalCacheFile, as filename: String, to folder: URL,
              policy: CopyConflictPolicy) throws -> URL? {
        let manager = FileManager.default
        let target = folder.resolvingSymlinksInPath().standardizedFileURL
        try validate(target)
        let source = URL(fileURLWithPath: file.url.path)
        let profiles = container.appendingPathComponent("Data/Documents/Profiles")
        let parts = source.standardizedFileURL.pathComponents.dropFirst(profiles.pathComponents.count)
        guard filename.safeName, !filename.hasPrefix("."), source.isPlainFile, source.inside(container),
              source.inside(profiles), let profile = parts.first, parts.dropFirst().starts(with: ["Caches", "Files"]),
              source.inside(profiles.appendingPathComponent(profile).appendingPathComponent("Caches/Files"))
        else { throw DockError("文件名或缓存路径无效。") }
        let temporary = target.appendingPathComponent(".wecom-\(UUID().uuidString).tmp")
        var committed = false
        defer {
            if !committed && !temporary.inside(container) { try? manager.removeItem(at: temporary) }
        }
        // A cache directory identifies the original attachment, even after an in-place edit.
        guard let sourceSize = try source.resourceValues(forKeys: [.fileSizeKey]).fileSize else {
            throw DockError("无法读取原文件大小。")
        }
        let sourceMD5 = try FileDigest.md5(source)
        try stageCopy(source, temporary)
        guard temporary.isPlainFile,
              let size = try temporary.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size == sourceSize, try FileDigest.md5(temporary) == sourceMD5 else {
            throw DockError("副本大小或 MD5 校验失败，请重新下载后再试。")
        }

        let original = target.appendingPathComponent(filename.normalized)
        let stem = original.deletingPathExtension().lastPathComponent
        let suffix = original.pathExtension.isEmpty ? "" : "." + original.pathExtension
        var candidate = original
        var counter = 1
        while true {
            // RENAME_EXCL closes the existence-check race with Finder and other writers.
            let flags = policy == .overwrite ? UInt32(0) : UInt32(RENAME_EXCL)
            let result = temporary.withUnsafeFileSystemRepresentation { src in
                candidate.withUnsafeFileSystemRepresentation { dest in
                    renamex_np(src, dest, flags)
                }
            }
            if result == 0 {
                committed = true
                return candidate
            }
            let code = errno
            guard code == EEXIST, policy != .overwrite else {
                throw DockError("保存失败（错误码 \(code)），请检查目标文件夹和可用空间。")
            }
            if policy == .skip { return nil }
            counter += 1
            candidate = target.appendingPathComponent("\(stem) (\(counter))\(suffix)")
        }
    }
}
