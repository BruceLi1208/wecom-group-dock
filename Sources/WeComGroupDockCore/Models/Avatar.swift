import Foundation
import CryptoKit

public enum AvatarSource {
    private static let hosts: Set<String> = ["wework.qpic.cn", "wwcdn.weixin.qq.com", "rescdn.qqmail.com",
                                             "p.qlogo.cn", "thirdwx.qlogo.cn"]

    public static func validated(_ text: String) -> URL? {
        guard text.utf8.count <= 2048, let url = URL(string: text), url.scheme?.lowercased() == "https",
              url.user == nil, url.password == nil, url.port == nil, url.fragment == nil,
              let host = url.host?.lowercased(), hosts.contains(host), url.path.count > 1 else { return nil }
        return url
    }

    public static func downloads(_ url: URL) -> [URL] {
        guard validated(url.absoluteString) != nil else { return [] }
        if url.host == "wework.qpic.cn", url.lastPathComponent == "0" {
            return [url.deletingLastPathComponent().appendingPathComponent("100"), url]
        }
        return [url]
    }

    public static func key(_ url: URL) -> String {
        Insecure.MD5.hash(data: Data(url.absoluteString.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    public static func cacheCandidates(for url: URL, in directory: URL) -> [URL] {
        let base = ["0", "100"].contains(url.lastPathComponent) ? url.deletingLastPathComponent() : url
        var seen = Set<URL>()
        return [url, base.appendingPathComponent("100"), base.appendingPathComponent("0")]
            .filter { seen.insert($0).inserted }.flatMap { candidate -> [URL] in
                let hash = key(candidate)
                return ["", ".png", ".jpg"].map { directory.appendingPathComponent(hash + $0) }
            }
    }
}

public enum AvatarGrid {
    public static func frames(count: Int) -> [CGRect] {
        let count = min(9, max(1, count))
        let columns = count == 1 ? 1 : count <= 4 ? 2 : 3
        let rows = (count + columns - 1) / columns
        let gap = 1.5
        let size = (38 - gap * Double(columns + 1)) / Double(columns)
        let step = size + gap
        var result: [CGRect] = []
        for row in 0..<rows {
            let cells = row == 0 ? count - (rows - 1) * columns : columns
            for col in 0..<cells {
                let x = gap + (Double(col) + Double(columns - cells) / 2) * step
                let y = gap + (Double(row) + Double(columns - rows) / 2) * step
                result.append(CGRect(x: x, y: y, width: size, height: size))
            }
        }
        return result
    }
}
