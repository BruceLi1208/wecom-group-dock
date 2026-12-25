import Foundation

struct Snapshot {
    var profile = ""
    var profiles = [String]()
    var settings = AppSettings()
    var groups = [GroupState]()
    var files = [HistoricalCacheFile]()
    var roots = [URL]()
    var issue: String?
}

// Accessed exclusively on DockCoordinator's serial work queue.
final class DockWorker {
    let locator: WeComPathLocator
    private var store: AppDatabase?
    private var copier: SafeFileCopyService { SafeFileCopyService(container: locator.container) }

    init(locator: WeComPathLocator = .standard, store: AppDatabase? = nil) {
        self.locator = locator
        self.store = store
    }

    func database() throws -> AppDatabase {
        if let store { return store }
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: true)
        let url = support.appendingPathComponent("WeComGroupDock/index.sqlite")
        guard !url.inside(locator.container) else { throw DockError("应用索引位置异常。") }
        let db = try AppDatabase(url: url)
        store = db
        return db
    }

    func update(_ profile: String, _ group: UInt64, change: (inout GroupPreferences) throws -> Void) throws {
        let db = try database()
        let key = "\(profile)/\(group)"
        var prefs = try db.get(key, fallback: GroupPreferences())
        try change(&prefs)
        try db.put(prefs, key: key)
    }

    func choose(_ url: URL, profile: String, group: UInt64) throws {
        let target = url.resolvingSymlinksInPath()
        try copier.validate(target)
        try update(profile, group) {
            $0.path = target.path
            $0.bookmark = try target.bookmarkData()
        }
    }

    private func resolve(_ prefs: inout GroupPreferences, key: String, db: AppDatabase) throws -> URL? {
        guard let data = prefs.bookmark else { return nil }
        var stale = false
        let target = try URL(resolvingBookmarkData: data, options: [.withoutUI, .withoutMounting],
                             bookmarkDataIsStale: &stale)
        try copier.validate(target)
        if stale || target.path != prefs.path {
            prefs.path = target.path
            prefs.bookmark = try target.bookmarkData()
            try db.put(prefs, key: key)
        }
        return target
    }

    func scan() throws -> Snapshot {
        let db = try database()
        var state = Snapshot()
        state.roots = [locator.documents]
        state.settings = try db.get("settings", fallback: AppSettings())
        do {
            let profiles = try locator.discover()
            state.profiles = profiles.map(\.lastPathComponent)
            guard let selected = profiles.first(where: { $0.lastPathComponent == state.settings.profile }) ?? profiles.first
                else { return state }
            state.profile = selected.lastPathComponent
            if state.settings.profile != state.profile {
                state.settings.profile = state.profile
                try db.put(state.settings, key: "settings")
            }
            state.roots += [selected, selected.appendingPathComponent("Caches/Files")]
            let groups = try locator.snapshot(selected)
            try db.transaction {
                state.files = try CacheFilesScanner.scan(profile: selected, indexURL: locator.index, db: db)
                let engine = FileAttributionEngine(state.files)
                let records = try engine.learn(profile: state.profile, db: db, groups: groups)
                let grouped = Dictionary(grouping: records) { $0.id.group }
                for group in groups {
                    let key = "\(state.profile)/\(group.id)"
                    var prefs = try db.get(key, fallback: GroupPreferences())
                    let recursive = prefs.recursive ?? state.settings.recursive
                    let items = grouped[group.id] ?? []
                    var folder = try? resolve(&prefs, key: key, db: db)
                    var matcher: DestinationSyncMatcher?
                    if let url = folder {
                        state.roots.append(url)
                        let sizes = Set(items.map { engine.match($0)?.size ?? $0.size })
                        matcher = try? DestinationSyncMatcher(folder: url, recursive: recursive, db: db, sizes: sizes)
                        if matcher == nil { folder = nil }
                    } else if let path = prefs.path {
                        state.roots.append(URL(fileURLWithPath: path))
                    }
                    let files = items.map { record -> GroupFileRecord in
                        let cache = engine.match(record)
                        let status = matcher?.status(record, cache: cache)
                            ?? (prefs.path == nil ? .needsFolder : .unavailable)
                        return GroupFileRecord(binding: record, cache: cache, status: status)
                    }.sorted {
                        if $0.status.selectable != $1.status.selectable { return $0.status.selectable }
                        return $0.date > $1.date
                    }
                    state.groups.append(GroupState(group: group, prefs: prefs, folder: folder,
                                                   recursive: recursive, files: files,
                                                   crawlState: try db.crawlState(profile: state.profile, groupId: group.id)))
                }
            }
        } catch {
            state.issue = error.localizedDescription
        }
        return state
    }


    func storeCrawl(_ result: CrawlResult, group: UInt64, profile: String) throws {
        let db = try database()
        let root = locator.profiles.appendingPathComponent(profile)
        let files = try CacheFilesScanner.scan(profile: root, indexURL: locator.index, db: db)
        let records = CrawledFileMatcher.match(groupId: group, entries: result.entries, cache: files)
        try db.replaceCrawledBindings(profile: profile, groupId: group, records: records, complete: result.complete)
    }

    func destination(_ group: GroupState, profile: String, custom: URL?) throws -> URL {
        if let custom {
            let folder = custom.resolvingSymlinksInPath()
            try copier.validate(folder)
            return folder
        }
        let db = try database(), key = "\(profile)/\(group.id)"
        var prefs = try db.get(key, fallback: GroupPreferences())
        guard let folder = try resolve(&prefs, key: key, db: db),
              folder.standardizedFileURL.path.normalized == group.folder?.standardizedFileURL.path.normalized else {
            throw DockError("保存路径已变更，请重新确认。")
        }
        return folder
    }

    func save(_ item: GroupFileRecord, cache: HistoricalCacheFile, folder: URL,
              profile: String, policy: CopyConflictPolicy) throws -> Bool {
        let db = try database()
        if item.binding.isCloudOnly {
            try db.transaction { try db.resolveCloud(item.binding, file: cache, profile: profile) }
        }
        let url: URL?
        do {
            url = try copier.copy(cache, as: item.name, to: folder, policy: policy)
        } catch {
            try db.log(item.id, profile: profile, path: folder.appendingPathComponent(item.name).path, result: "failed")
            throw error
        }
        try db.log(item.id, profile: profile, path: (url ?? folder.appendingPathComponent(item.name)).path,
                   result: url == nil ? "skipped" : "saved")
        return url != nil
    }
}
