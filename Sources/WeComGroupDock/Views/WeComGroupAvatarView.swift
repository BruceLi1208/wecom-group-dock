import SwiftUI
import ImageIO
import WeComGroupDockCore

protocol AvatarProviding: Sendable {
    func image(_ address: String) async -> CGImage?
}

// Only the GUI window controller supplies a store. Preview hosts never start I/O.
actor WeComAvatarStore: AvatarProviding {
    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                        completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    private let session: URLSession
    private let memory = NSCache<NSURL, CGImage>()
    private var pending = [URL: Task<CGImage?, Never>]()
    private var waiting = [CheckedContinuation<Void, Never>]()
    private var active = 0
    private let wecom = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
        "Library/Containers/com.tencent.WeWorkMac/Data/Library/Caches/com.hackemist.SDImageCache/default")
    private let own = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
        "Library/Application Support/WeComGroupDock/AvatarCache")
    private let limit = 2 * 1024 * 1024

    init() {
        memory.countLimit = 256
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 5
        config.httpMaximumConnectionsPerHost = 4
        session = URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
    }

    func image(_ address: String) async -> CGImage? {
        guard let url = AvatarSource.validated(address), !Task.isCancelled else { return nil }
        if let image = memory.object(forKey: url as NSURL) { return image }
        if let task = pending[url] { return await task.value }
        let task = Task { await resolve(url) }
        pending[url] = task
        let result = await task.value
        if let result { memory.setObject(result, forKey: url as NSURL) }
        pending[url] = nil
        return result
    }

    private func resolve(_ url: URL) async -> CGImage? {
        let target = own.appendingPathComponent(AvatarSource.key(url) + ".img")
        for path in AvatarSource.cacheCandidates(for: url, in: wecom) + [target] {
            guard let info = try? path.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  info.isRegularFile == true, let size = info.fileSize, size <= limit,
                  let data = try? Data(contentsOf: path), let image = decode(data) else { continue }
            return image
        }
        if active < 4 { active += 1 } else {
            await withCheckedContinuation { waiting.append($0) }
        }
        defer {
            if waiting.isEmpty { active -= 1 } else { waiting.removeFirst().resume() }
        }
        for candidate in AvatarSource.downloads(url) {
            do {
                let (bytes, response) = try await session.bytes(from: candidate)
                guard (response as? HTTPURLResponse)?.statusCode == 200, response.expectedContentLength <= limit
                else { bytes.task.cancel(); continue }
                var data = Data()
                for try await byte in bytes {
                    if data.count == limit { bytes.task.cancel(); break }
                    data.append(byte)
                }
                guard data.count < limit, let image = decode(data) else { continue }
                if own.resolvingSymlinksInPath().standardizedFileURL.path == own.standardizedFileURL.path {
                    try? FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
                    try? data.write(to: target, options: .atomic)
                }
                return image
            } catch { continue }
        }
        return nil
    }

    private func decode(_ data: Data) -> CGImage? {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 100]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let bitmap = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let image = NSImage(cgImage: bitmap, size: .zero)
        return image.isValid ? bitmap : nil
    }
}

struct WeComGroupAvatarView: View {
    let group: GroupChat
    let store: (any AvatarProviding)?
    @Environment(\.colorScheme) private var scheme
    @State private var icon: CGImage?
    private static let palette = ["4C8DF6", "5AA9F7", "6D83F2", "4DB8A8", "6889B3"].map { Color(hex: $0) }

    var body: some View {
        let urls = group.avatarURLs
        let frames = AvatarGrid.frames(count: urls.isEmpty ? max(4, group.memberCount) : urls.count)
        let dark = scheme == .dark
        ZStack(alignment: .topLeading) {
            (dark ? Color.white.opacity(0.11) : Color(red: 0.88, green: 0.90, blue: 0.92))
            if let icon {
                Image(decorative: icon, scale: 1).resizable().scaledToFill().frame(width: 38, height: 38)
            } else {
                ForEach(frames.indices, id: \.self) { index in
                    let rect = frames[index]
                    let seed = group.id &* 31 &+ UInt64(clamping: group.memberCount) &+ UInt64(index * 3 + index / 4)
                    Tile(url: urls.indices.contains(index) ? urls[index] : nil, store: store,
                         color: Self.palette[Int(seed % 5)], size: rect.width)
                        .offset(x: rect.minX, y: rect.minY)
                }
            }
        }.frame(width: 38, height: 38).clipShape(Glass.curve(7))
            .overlay(Glass.curve(7).strokeBorder(.white.opacity(dark ? 0.22 : 0.65), lineWidth: 0.5))
            .accessibilityHidden(true)
            .task(id: urls.isEmpty ? group.groupIconURL : nil) {
                icon = nil
                if urls.isEmpty, let url = group.groupIconURL, let image = await store?.image(url), !Task.isCancelled {
                    icon = image
                }
            }
    }

    private struct Tile: View {
        let url: String?
        let store: (any AvatarProviding)?
        let color: Color
        let size: CGFloat
        @State private var image: CGImage?
        var body: some View {
            ZStack {
                if let image { Image(decorative: image, scale: 1).resizable().scaledToFill() }
                else {
                    color
                    Image(systemName: "person.fill").font(.system(size: size * 0.67)).foregroundStyle(.white)
                }
            }.frame(width: size, height: size).clipShape(Glass.curve(1.5))
                .task(id: url) {
                    image = nil
                    if let url, let result = await store?.image(url), !Task.isCancelled { image = result }
                }
        }
    }
}
