import Foundation
import CoreServices

// All callbacks and lifetime transitions run on the main queue.
final class WeComRealtimeWatcher {
    private var stream: FSEventStreamRef?
    private var roots = [String]()
    private var documents = ""
    private var destinations = [String]()
    private var task: DispatchWorkItem?
    private let changed: () -> Void
    private let ignoreOwnChanges: Bool

    init(ignoreOwnChanges: Bool = true, changed: @escaping () -> Void) {
        self.ignoreOwnChanges = ignoreOwnChanges
        self.changed = changed
    }

    func watch(_ paths: [URL], documents base: URL) -> Bool {
        documents = base.path.normalized
        destinations = paths.map { $0.path.normalized }.filter { $0 != documents && !$0.hasPrefix(documents + "/") }
        let requested = Array(Set(paths.map(\.path))).sorted()
        if requested == roots, stream != nil { return true }
        stop()
        roots = requested
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, pointer, count, paths, flags, _ in
            guard let pointer else { return }
            let watcher = Unmanaged<WeComRealtimeWatcher>.fromOpaque(pointer).takeUnretainedValue()
            let names = paths.assumingMemoryBound(to: UnsafePointer<CChar>.self)
            let forced = UInt32(kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagRootChanged)
            for i in 0..<count where flags[i] & forced != 0 || watcher.relevant(String(cString: names[i])) {
                watcher.debounce()
                break
            }
        }
        var flags = UInt32(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagWatchRoot |
                           kFSEventStreamCreateFlagNoDefer)
        if ignoreOwnChanges { flags |= UInt32(kFSEventStreamCreateFlagIgnoreSelf) }
        guard let created = FSEventStreamCreate(nil, callback, &context, roots as CFArray,
                    FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.06, flags) else { return false }
        stream = created
        FSEventStreamSetDispatchQueue(created, .main)
        guard FSEventStreamStart(created) else { stop(); return false }
        return true
    }

    // FSEvents reports all descendants of the Documents root, including unrelated
    // chat activity. Do not let those writes keep resetting the debounce timer.
    private func relevant(_ raw: String) -> Bool {
        let path = raw.normalized
        if destinations.contains(where: { path == $0 || path.hasPrefix($0 + "/") }) { return true }
        if path == documents || path.hasPrefix(documents + "/local_storage_index.db") { return true }
        let profiles = documents + "/Profiles"
        if path == profiles { return true }
        guard path.hasPrefix(profiles + "/") else { return false }
        let components = path.dropFirst(profiles.count + 1).split(separator: "/")
        if components.count <= 1 { return true }
        if components[1] == "conv_snapshot" { return true }
        return components[1] == "Caches" && (components.count == 2 || components[2] == "Files")
    }

    private func debounce() {
        task?.cancel()
        let job = DispatchWorkItem { [weak self] in self?.changed() }
        task = job
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: job)
    }

    private func stop() {
        task?.cancel()
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }

    deinit { stop() }
}
