import Foundation
@testable import WeComGroupDockCore

struct FailedCheck: Error, CustomStringConvertible {
    let description: String
    init(_ text: String) { description = text }
}

func check(_ condition: @autoclosure () throws -> Bool,
           file: StaticString = #fileID, line: UInt = #line) throws {
    if try !condition() { throw FailedCheck("\(file):\(line)") }
}

func rejects<T>(_ operation: () throws -> T, file: StaticString = #fileID, line: UInt = #line) throws {
    do { _ = try operation() } catch { return }
    throw FailedCheck("Expected rejection at \(file):\(line)")
}

final class Fixture {
    let root: URL
    let locator: WeComPathLocator
    let profile: URL
    let destination: URL
    let store: URL
    var db: AppDatabase
    let manager = FileManager.default

    init() throws {
        let project = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        root = project.appendingPathComponent(".build/fixtures/\(UUID().uuidString)")
        locator = WeComPathLocator(documents: root.appendingPathComponent("WeCom/Data/Documents"))
        profile = locator.profiles.appendingPathComponent("42")
        destination = root.appendingPathComponent("saved")
        store = root.appendingPathComponent("store.sqlite")
        db = try AppDatabase(url: store)
        try manager.createDirectory(at: destination, withIntermediateDirectories: true)
        try manager.createDirectory(at: profile, withIntermediateDirectories: true)
    }

    @discardableResult
    func write(_ path: URL, _ text: String) throws -> URL {
        try manager.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: path)
        return path
    }

    func cache(_ name: String = "报告 (1).txt", text: String = "abc") throws -> HistoricalCacheFile {
        let url = try write(profile.appendingPathComponent("Caches/Files/2026-12/blob/\(name)"), text)
        return HistoricalCacheFile(url: url, md5: try FileDigest.md5(url), size: Int64(text.utf8.count),
                                   date: Date(), month: "2026-12")
    }

    deinit { try? manager.removeItem(at: root) }
}

#if LOCAL_TEST_RUNNER
@main
enum LocalTestRunner {
    static func main() {
        let cases: [(String, () throws -> Void)] = [
            ("FileCategoryTests.classify", FileCategoryTests.classify),
            ("FileCategoryTests.counts", FileCategoryTests.counts),
            ("multi-select toggle, zero-count removal and all reset", FileCategoryTests.toggle),
            ("FileCategoryTests.filters", FileCategoryTests.filters),
            ("WeComAutoCrawlerTests.progress", WeComAutoCrawlerTests.progress),
            ("WeComAutoCrawlerTests.saveProgress", WeComAutoCrawlerTests.saveProgress),
            ("Adaptive chrome and measured titlebar", PresentationTests.chrome),
            ("Non-fullscreen zoom and display bounds", PresentationTests.zoom),
            ("PresentationTests.windows", PresentationTests.windows),
            ("PresentationTests.settings", PresentationTests.settings),
            ("PresentationTests.colors", PresentationTests.colors),
            ("PresentationTests.width", PresentationTests.width),
            ("PresentationTests.avatars", PresentationTests.avatars),
            ("PresentationTests.malformed", PresentationTests.malformed),
            ("PresentationTests.geometry", PresentationTests.geometry),
            ("PresentationTests.cache", PresentationTests.cache),
            ("group filtering and file metadata", SnapshotTests.groups),
            ("truncated, malformed and shifted frames", SnapshotTests.frames),
            ("non-file and unsafe attachments", SnapshotTests.ignored),
            ("cache enumeration retry and persistent failure", CacheTests.retry),
            ("profile discovery", CacheTests.profiles),
            ("Office lock files and Windows metadata", CacheTests.temporaryFiles),
            ("sanitized read-only diagnostic and fatal parse handling", CacheTests.diagnostic),
            ("FSEvents snapshot, cache, index and destination", CacheTests.events),
            ("file-only index, cache filters and hash fallback", CacheTests.cache),
            ("content, recursive folders and rename", MatcherTests.content),
            ("Unicode, name/size priority and conflicts", MatcherTests.name),
            ("folder independence and deletion", MatcherTests.independence),
            ("rename, skip, overwrite, original intact", CopyTests.policies),
            ("checksum and size rejection with cleanup", CopyTests.integrity),
            ("live edited cache copy and renamed match", CopyTests.edited),
            ("unsafe targets and traversal", CopyTests.boundaries),
            ("SQLite reopening and profile isolation", AttributionTests.persistence),
            ("snapshot and cache reconciliation", AttributionTests.layers),
            ("legacy SQLite JSON preferences", AttributionTests.legacy),
            ("full and partial crawl replacement", AttributionTests.replacement),
            ("group title normalization", AttributionTests.names),
            ("WeCom formatted sizes and rounding", FileSizeParserTests.sizes),
            ("version assignment, Unicode and case fallback", CrawledFileMatcherTests.versions),
            ("stable cloud IDs and frame deduplication", CrawledFileMatcherTests.stableIDs),
            ("cloud destination statuses and conflicts", MatcherTests.cloud),
            ("adaptive sidebar finds missed row and all 250 positions", WeComAutoCrawlerTests.adaptiveSidebar),
            ("sidebar step bounds and full sweep for missing group", WeComAutoCrawlerTests.sidebarBounds),
            ("AX selection, lazy rebound, top signature and stable probes", WeComAutoCrawlerTests.sweep),
            ("header mismatch and safety budget", WeComAutoCrawlerTests.safety),
            ("file row extraction and non-file rejection", WeComAutoCrawlerTests.extraction),
            ("switch cancellation interrupts history wait", WeComAutoCrawlerTests.cancellation),
            ("cloud staging, fallback click, default and Save As", WeComAutoCrawlerTests.download),
            ("mixed batch saves local first and continues past expired file", WeComAutoCrawlerTests.mixed),
            ("growing partial renews timeout and blocks early copy", WeComAutoCrawlerTests.growing),
            ("WeDrive expiry and timeout", WeComAutoCrawlerTests.expiry),
            ("download, bookmark, copy, relaunch and Finder deletion", AttributionTests.workflow)
        ]
        var failures = 0
        for (name, test) in cases {
            do { try test(); print("PASS \(name)") }
            catch { failures += 1; print("FAIL \(name) — \(error)") }
        }
        print("Executed \(cases.count) tests, \(failures) failures, 0 skipped")
        if failures != 0 { exit(1) }
    }
}
#else
import XCTest

final class WeComGroupDockTests: XCTestCase {
    func testFilteringAndFiles() throws { try SnapshotTests.groups() }
    func testBadFraming() throws { try SnapshotTests.frames() }
    func testIgnoredAttachments() throws { try SnapshotTests.ignored() }
    func testCacheRetry() throws { try CacheTests.retry() }
    func testProfiles() throws { try CacheTests.profiles() }
    func testTemporaryFiles() throws { try CacheTests.temporaryFiles() }
    func testDiagnostic() throws { try CacheTests.diagnostic() }
    func testEvents() throws { try CacheTests.events() }
    func testCacheAndIndex() throws { try CacheTests.cache() }
    func testContent() throws { try MatcherTests.content() }
    func testName() throws { try MatcherTests.name() }
    func testIndependentFolders() throws { try MatcherTests.independence() }
    func testCopyPolicies() throws { try CopyTests.policies() }
    func testIntegrity() throws { try CopyTests.integrity() }
    func testEditedCache() throws { try CopyTests.edited() }
    func testBoundaries() throws { try CopyTests.boundaries() }
    func testPersistence() throws { try AttributionTests.persistence() }
    func testAttributionTests_layers() throws { try AttributionTests.layers() }
    func testAttributionTests_legacy() throws { try AttributionTests.legacy() }
    func testAttributionTests_replacement() throws { try AttributionTests.replacement() }
    func testAttributionTests_names() throws { try AttributionTests.names() }
    func testFileSizeParserTests_sizes() throws { try FileSizeParserTests.sizes() }
    func testCrawledFileMatcherTests_versions() throws { try CrawledFileMatcherTests.versions() }
    func testCrawledFileMatcherTests_stableIDs() throws { try CrawledFileMatcherTests.stableIDs() }
    func testMatcherTests_cloud() throws { try MatcherTests.cloud() }
    func testAdaptiveSidebar() throws { try WeComAutoCrawlerTests.adaptiveSidebar() }
    func testSidebarBounds() throws { try WeComAutoCrawlerTests.sidebarBounds() }
    func testWeComAutoCrawlerTests_sweep() throws { try WeComAutoCrawlerTests.sweep() }
    func testWeComAutoCrawlerTests_safety() throws { try WeComAutoCrawlerTests.safety() }
    func testWeComAutoCrawlerTests_extraction() throws { try WeComAutoCrawlerTests.extraction() }
    func testWeComAutoCrawlerTests_cancellation() throws { try WeComAutoCrawlerTests.cancellation() }
    func testWeComAutoCrawlerTests_download() throws { try WeComAutoCrawlerTests.download() }
    func testWeComAutoCrawlerTests_expiry() throws { try WeComAutoCrawlerTests.expiry() }
    func testMixed() throws { try WeComAutoCrawlerTests.mixed() }
    func testGrowing() throws { try WeComAutoCrawlerTests.growing() }
    func testFileCategoryTests_classify() throws { try FileCategoryTests.classify() }
    func testFileCategoryTests_counts() throws { try FileCategoryTests.counts() }
    func testCategoryToggle() throws { try FileCategoryTests.toggle() }
    func testFileCategoryTests_filters() throws { try FileCategoryTests.filters() }
    func testWeComAutoCrawlerTests_progress() throws { try WeComAutoCrawlerTests.progress() }
    func testWeComAutoCrawlerTests_saveProgress() throws { try WeComAutoCrawlerTests.saveProgress() }
    func testChrome() throws { try PresentationTests.chrome() }
    func testZoom() throws { try PresentationTests.zoom() }
    func testPresentation_windows() throws { try PresentationTests.windows() }
    func testPresentation_settings() throws { try PresentationTests.settings() }
    func testPresentation_colors() throws { try PresentationTests.colors() }
    func testPresentation_width() throws { try PresentationTests.width() }
    func testPresentation_avatars() throws { try PresentationTests.avatars() }
    func testPresentation_malformed() throws { try PresentationTests.malformed() }
    func testPresentation_geometry() throws { try PresentationTests.geometry() }
    func testPresentation_cache() throws { try PresentationTests.cache() }
    func testWorkflow() throws { try AttributionTests.workflow() }
}
#endif
