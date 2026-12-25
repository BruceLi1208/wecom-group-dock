import AppKit
import Combine

@MainActor
public final class DockCoordinator: ObservableObject {
    @Published private var snapshot = Snapshot()
    @Published public private(set) var selected: UInt64?
    @Published public private(set) var crawling: UInt64?
    @Published public private(set) var operationProgress: OperationProgress?
    public private(set) var operationGroupID: UInt64?
    private var generation = 0
    @Published public private(set) var saving = false
    private var cancellation: CrawlCancellation?
    private let automation = DispatchQueue(label: "dock.automation", qos: .userInitiated)
    private var pendingVisit: UInt64?
    public var hudVisible = false
    @Published public var selection = Set<FileID>()
    @Published public private(set) var permission = PermissionStatus()
    @Published public private(set) var activeWeComGroupId: UInt64?
    @Published public private(set) var busy = false
    @Published public private(set) var issue: String?
    @Published public private(set) var toast: String?
    public var groups: [GroupState] { snapshot.groups }
    public var settings: AppSettings { snapshot.settings }
    public var profiles: [String] { snapshot.profiles }
    public var profile: String { snapshot.profile }
    public var total: Int { groups.filter { $0.folder != nil }.reduce(0) { $0 + $1.pending.count } }
    public func group(_ id: UInt64?) -> GroupState? { groups.first { $0.id == id } }

    private let queue = DispatchQueue(label: "dock.scan", qos: .userInitiated)
    private let axQueue = DispatchQueue(label: "dock.accessibility", qos: .utility)
    private let worker = DockWorker()
    private var polling = false
    private var styleRevision = 0
    private var pendingStyle: AppSettings?
    private var styleWrite: Task<Void, Never>?
    private var queued = 0
    private var rescan = false
    private var timer: Timer?
    private var clearToast: Task<Void, Never>?
    private lazy var watcher = WeComRealtimeWatcher { [weak self] in self?.refresh() }

    public init() {}

    #if DEBUG
    // Synthetic state for offscreen rendering. No polling, file scans or database access.
    init(preview: Snapshot, selected: UInt64, progress: OperationProgress?, checked: Set<FileID>) {
        snapshot = preview
        self.selected = selected
        selection = checked
        permission = PermissionStatus(trusted: true, running: true)
        operationProgress = progress
        operationGroupID = progress == nil ? nil : selected
        crawling = operationGroupID
    }
    #endif

    public func start() {
        refresh()
        poll()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.poll() }
        }
    }

    private func poll() {
        guard !polling else { return }
        let chats = groups.map(\.group), user = profile
        let enabled = settings.accessibility && settings.follow && hudVisible && cancellation == nil
        polling = true
        axQueue.async {
            let status = WeComAccessibilityObserver.permission()
            let id = enabled && status.trusted && status.running && !chats.isEmpty
                ? WeComAccessibilityObserver.currentGroup(chats) : nil
            DispatchQueue.main.async {
                self.polling = false
                guard self.profile == user else { return }
                if status.trusted != self.permission.trusted || status.running != self.permission.running {
                    self.permission = status
                }
                if self.cancellation == nil && self.activeWeComGroupId != id { self.activeWeComGroupId = id }
                self.tryVisit()
            }
        }
    }

    public func notify(_ text: String) {
        clearToast?.cancel()
        toast = text
        clearToast = Task {
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { toast = nil }
        }
    }

    public func refresh() {
        if busy { rescan = true; return }
        submit { _, _ in nil }
    }

    private func submit(_ action: @escaping (DockWorker, String) throws -> String?) {
        let user = profile
        queued += 1
        busy = true
        queue.async { [worker] in
            let result = Result { () -> (Snapshot, String?) in
                let message = try action(worker, user)
                return (try worker.scan(), message)
            }
            DispatchQueue.main.async {
                switch result {
                case .failure(let error):
                    self.issue = error.localizedDescription
                case .success(let (next, message)):
                    if self.profile != next.profile {
                        self.stop()
                        self.pendingVisit = nil
                        self.activeWeComGroupId = nil
                        self.selected = nil
                        self.selection.removeAll()
                    }
                    if self.settings.accessibility && !next.settings.accessibility { self.stop() }
                    var merged = next
                    if let pending = self.pendingStyle { merged.settings.copyStyle(from: pending) }
                    self.snapshot = merged
                    self.issue = next.issue
                    if self.group(self.selected) == nil {
                        self.selected = self.groups.first { !$0.prefs.hidden }?.id
                        self.pendingVisit = self.selected
                    }
                    self.selection.formIntersection(self.groups.flatMap { $0.pending.map(\.id) })
                    if !self.watcher.watch(next.roots, documents: worker.locator.documents), self.issue == nil {
                        self.issue = "实时监控启动失败，请点重试或手动刷新。"
                    }
                    if let message { self.notify(message) }
                }
                self.queued -= 1
                if self.queued == 0 {
                    self.busy = false
                    if self.rescan { self.rescan = false; self.refresh() }
                    else { self.tryVisit() }
                }
            }
        }
    }

    // Visual changes should never enqueue a full rescan during a color drag.
    public func style(_ change: (inout AppSettings) -> Void) {
        var latest = settings
        change(&latest)
        snapshot.settings.copyStyle(from: latest)
        pendingStyle = latest
        styleRevision &+= 1
        styleWrite?.cancel()
        styleWrite = Task {
            do { try await Task.sleep(for: .milliseconds(160)) } catch { return }
            persistStyle()
        }
    }

    private func persistStyle() {
        guard let latest = pendingStyle else { return }
        let revision = styleRevision
        queue.async { [worker] in
            let result = Result {
                let db = try worker.database()
                var stored = try db.get("settings", fallback: AppSettings())
                stored.copyStyle(from: latest)
                try db.put(stored, key: "settings")
            }
            DispatchQueue.main.async {
                guard self.styleRevision == revision else { return }
                self.pendingStyle = nil
                if case .failure(let error) = result { self.notify(error.localizedDescription) }
            }
        }
    }

    public func configure(_ change: @escaping (inout AppSettings) -> Void) {
        submit { worker, _ in
            let db = try worker.database()
            var prefs = try db.get("settings", fallback: AppSettings())
            change(&prefs)
            try db.put(prefs, key: "settings")
            return nil
        }
    }

    public func edit(_ id: UInt64, _ change: @escaping (inout GroupPreferences) -> Void) {
        submit { worker, user in
            try worker.update(user, id, change: change)
            return nil
        }
    }


    public func requestPermission() { WeComAccessibilityObserver.request() }

    private func pick(_ group: GroupState, custom: Bool) -> URL? {
        let user = profile
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = custom ? "另存为" : "选择保存文件夹"
        panel.message = custom ? "选择本次保存的文件夹，不更改群默认路径" : "为「\(group.group.name)」设置文件保存路径"
        panel.directoryURL = group.folder
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, profile == user else { return nil }
        return panel.url
    }

    public func chooseFolder(_ group: GroupState) {
        guard let url = pick(group, custom: false) else { return }
        submit { worker, user in
            try worker.choose(url, profile: user, group: group.id)
            return "已更新保存路径"
        }
    }

    public func selectGroup(_ id: UInt64?) {
        if !saving, crawling != nil, crawling != id { stop() }
        if !saving { activeWeComGroupId = nil }
        selected = id
        if crawling == id && id != nil { return }
        pendingVisit = id
        tryVisit()
    }

    private func tryVisit() {
        guard let id = pendingVisit, id == selected, let item = group(id), !busy, cancellation == nil,
              permission.trusted, permission.running, settings.accessibility else { return }
        pendingVisit = nil
        if item.crawlState == nil { crawlGroup(id, force: false) }
    }

    public func stop() {
        cancellation?.cancel()
        cancellation = nil
        crawling = nil
        saving = false
        generation &+= 1
        operationGroupID = nil
        operationProgress = nil
        pendingVisit = nil
    }

    public func terminate() {
        stop()
        timer?.invalidate()
        styleWrite?.cancel()
        if pendingStyle != nil {
            persistStyle()
            queue.sync {}
        }
        // Main-window automation never opens a Message Manager or owns a user window.
    }

    public func crawlGroup(_ id: UInt64, force: Bool = true) {
        guard let item = group(id), force || item.crawlState == nil else { return }
        startCrawls([item.group], pinned: false)
    }

    public func crawlAllPinned() {
        startCrawls(groups.filter { $0.group.isPinned && !$0.prefs.hidden }.map(\.group), pinned: true)
    }

    private func startCrawls(_ chats: [GroupChat], pinned: Bool) {
        guard !saving else { return }
        guard let first = chats.first else { notify("暂无可抓取的置顶群"); return }
        guard settings.accessibility, permission.trusted else { notify("请先启用并授权辅助功能"); return }
        guard permission.running else { notify("请先登录企业微信"); return }
        stop()
        let token = CrawlCancellation(), user = profile
        let duplicateNames = Set(Dictionary(grouping: groups) {
            WeComAccessibilityObserver.normalized($0.group.name)
        }.filter { $0.value.count > 1 }.keys)
        cancellation = token
        crawling = first.id
        operationGroupID = first.id
        operationProgress = OperationProgress(kind: pinned ? .crawlPinned : .crawlGroup, title: "定位中", fraction: 0)
        activeWeComGroupId = nil
        automation.async { [queue, worker] in
            let crawler = WeComAutoCrawler(backend: LiveWeComAXBackend(token: token), token: token)
            var messages = [String](), count = 0
            for (offset, chat) in chats.enumerated() {
                do {
                    try token.check()
                    if duplicateNames.contains(WeComAccessibilityObserver.normalized(chat.name)) {
                        throw DockError("存在同名群，无法安全定位。")
                    }
                    let result = try crawler.crawl(chat) { update in
                        let current = OperationProgress(
                            kind: pinned ? .crawlPinned : .crawlGroup,
                            title: pinned ? "置顶群 \(offset + 1)/\(chats.count)" : update.stage,
                            detail: pinned ? "\(chat.name) · \(count + update.discoveredCount)" :
                                (update.discoveredCount > 0 ? "已发现 \(update.discoveredCount)" : nil),
                            fraction: (Double(offset) + update.fraction) / Double(chats.count))
                        DispatchQueue.main.async {
                            guard self.cancellation === token else { return }
                            self.operationGroupID = chat.id
                            self.crawling = chat.id
                            self.operationProgress = current
                        }
                    }
                    try token.check()
                    try queue.sync {
                        try token.check()
                        try worker.storeCrawl(result, group: chat.id, profile: user)
                    }
                    count += result.entries.count
                    if !result.complete { messages.append("已达抓取上限，已保留部分结果。") }
                    DispatchQueue.main.async { if self.cancellation === token { self.refresh() } }
                } catch is CancellationError { return }
                catch { messages.append(error.localizedDescription) }
            }
            let issue = messages.first.map { "\(messages.count) 个群未完成。\($0)" }
            let detail = "共发现 \(count) 个文件"
            DispatchQueue.main.async { self.finish(token, issue: issue, detail: detail) }
        }
    }

    private func finish(_ token: CrawlCancellation, issue: String? = nil, detail: String? = nil) {
        guard cancellation === token, let kind = operationProgress?.kind else { return }
        cancellation = nil
        crawling = nil
        saving = false
        if let issue {
            operationProgress = nil
            operationGroupID = nil
            notify(issue)
        } else {
            operationProgress = OperationProgress(kind: kind, title: kind == .save ? "保存完成" : "抓取完成",
                                                  detail: detail, fraction: 1, isComplete: true)
            let current = generation
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(900))
                guard let self, self.generation == current else { return }
                self.operationGroupID = nil
                self.operationProgress = nil
            }
        }
        refresh()
    }

    public func checked(_ group: GroupState) -> [GroupFileRecord] {
        group.pending.filter { selection.contains($0.id) }
    }

    public func toggleAll(_ files: [GroupFileRecord]) {
        let ids = Set(files.filter(\.status.selectable).map(\.id))
        if selection.isSuperset(of: ids) { selection.subtract(ids) } else { selection.formUnion(ids) }
    }

    public func saveAs(_ group: GroupState, single: GroupFileRecord? = nil) {
        guard let folder = pick(group, custom: true) else { return }
        save(group, customDestination: folder, single: single)
    }

    public func save(_ group: GroupState, customDestination: URL? = nil, single: GroupFileRecord? = nil) {
        guard !saving, !busy else { return }
        var target = customDestination
        let needsDefault = target == nil && group.folder == nil
        if needsDefault {
            guard let url = pick(group, custom: false) else { return }
            target = url
        }
        let records = single.map { [$0] } ?? checked(group)
        guard !records.isEmpty else { return }
        stop()
        let token = CrawlCancellation(), user = profile, policy = settings.policy, chosen = target
        let unique = groups.filter {
            WeComAccessibilityObserver.normalized($0.group.name) == WeComAccessibilityObserver.normalized(group.group.name)
        }.count == 1
        let allowed = settings.accessibility && permission.trusted && permission.running
        cancellation = token
        saving = true
        operationGroupID = group.id
        operationProgress = OperationProgress(kind: .save, title: "准备保存", fraction: 0)
        automation.async { [queue, worker] in
            let crawler = WeComAutoCrawler(backend: LiveWeComAXBackend(token: token), token: token)
            let folder: URL
            do {
                folder = try queue.sync {
                    if needsDefault, let chosen { try worker.choose(chosen, profile: user, group: group.id) }
                    return try worker.destination(group, profile: user, custom: chosen)
                }
            } catch {
                let message = error.localizedDescription
                DispatchQueue.main.async { self.finish(token, issue: message) }
                return
            }
            let root = worker.locator.profiles.appendingPathComponent(user)
            do {
                let batch = try FileSaveBatch.run(records, token: token, download: { item in
                    guard allowed else { throw DockError("下载云端文件需要登录企微并授权辅助功能。") }
                    guard unique else { throw DockError("存在同名群，无法安全下载。") }
                    return try crawler.downloadCloudFile(item.binding, group: group.group, profile: root)
                }, copy: { item, file in
                    try queue.sync {
                        try token.check()
                        return try worker.save(item, cache: file, folder: folder, profile: user, policy: policy)
                    }
                }, progress: { fraction, title, detail in
                    let update = OperationProgress(kind: .save, title: title, detail: detail, fraction: fraction)
                    DispatchQueue.main.async { if self.cancellation === token { self.operationProgress = update } }
                }, copied: { id in
                    DispatchQueue.main.async {
                        if self.cancellation === token {
                            self.selection.remove(id)
                            self.refresh()
                        }
                    }
                })
                DispatchQueue.main.async {
                    self.finish(token, issue: batch.errors.isEmpty ? nil : batch.summary, detail: batch.summary)
                }
            } catch {
                DispatchQueue.main.async { self.finish(token, issue: "已停止保存") }
            }
        }
    }
}
