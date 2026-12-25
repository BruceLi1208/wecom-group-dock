import AppKit
import ApplicationServices

struct WeComAccessibilityObserver {
    static func normalized(_ title: String) -> String {
        title.normalized.replacingOccurrences(of: #"\s*[(（]\s*\d+\s*[)）]\s*$"#,
                                               with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func permission() -> PermissionStatus {
        PermissionStatus(trusted: AXIsProcessTrusted(), running: application != nil)
    }

    static func request() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private static var application: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.tencent.WeWorkMac").first
    }

    // Header-only lookup for the optional HUD follow mode. No file attribution here.
    static func currentGroup(_ chats: [GroupChat]) -> UInt64? {
        let backend = LiveWeComAXBackend(token: CrawlCancellation())
        guard (try? backend.connect()) != nil, let title = try? backend.header() else { return nil }
        let matches = chats.filter { normalized($0.name) == normalized(title) }
        return matches.count == 1 ? matches.first?.id : nil
    }
}
