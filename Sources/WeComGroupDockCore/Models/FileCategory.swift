import Foundation

public enum FileStatusFilter: Int, CaseIterable, Hashable {
    case all = 0, unsaved, saved
}

public enum FileCategory: String, CaseIterable, Identifiable, Hashable, Codable {
    case ppt, word, pdf, excel, image, archive, media, text, other
    public var id: Self { self }

    public var title: String {
        switch self {
        case .ppt: "PPT"
        case .word: "Word"
        case .pdf: "PDF"
        case .excel: "Excel"
        case .image: "图片"
        case .archive: "压缩包"
        case .media: "音视频"
        case .text: "文本"
        case .other: "其他"
        }
    }

    public var symbol: String {
        switch self {
        case .ppt: "play.rectangle.fill"
        case .word: "doc.text.fill"
        case .pdf: "doc.richtext.fill"
        case .excel: "tablecells.fill"
        case .image: "photo.fill"
        case .archive: "archivebox.fill"
        case .media: "film.fill"
        case .text: "doc.plaintext.fill"
        case .other: "doc.fill"
        }
    }

    public static func classify(filename: String) -> Self {
        let name = filename.trimmingCharacters(in: .whitespacesAndNewlines) as NSString
        switch name.pathExtension.lowercased() {
        case "ppt", "pptx", "key", "pps", "ppsx", "odp": return .ppt
        case "doc", "docx", "rtf", "pages", "odt", "wps": return .word
        case "pdf": return .pdf
        case "xls", "xlsx", "csv", "numbers", "ods", "tsv": return .excel
        case "png", "jpg", "jpeg", "heic", "heif", "webp", "gif", "bmp", "tif", "tiff", "svg", "psd": return .image
        case "zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz", "dmg": return .archive
        case "mp4", "mov", "m4v", "mkv", "avi", "webm", "mp3", "m4a", "wav", "aac", "flac": return .media
        case "txt", "md", "markdown", "json", "xml", "yaml", "yml", "html", "css", "js", "ts", "py", "java", "swift", "c", "cpp", "h", "ipynb", "tex": return .text
        default: return .other
        }
    }

    public static func availableCategories(in files: [GroupFileRecord]) -> [(category: Self, count: Int)] {
        let counts = files.reduce(into: [Self: Int]()) { $0[$1.category, default: 0] += 1 }
        return allCases.compactMap { category in counts[category].map { (category, $0) } }
    }

    public func toggling(in selected: Set<Self>, available: Set<Self>) -> Set<Self> {
        var next = selected
        if !next.insert(self).inserted { next.remove(self) }
        return !available.isEmpty && next.isSuperset(of: available) ? [] : next
    }

    public static func filter(_ files: [GroupFileRecord], query: String, status: FileStatusFilter,
                              categories: Set<Self>) -> [GroupFileRecord] {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return files.filter {
            (status == .all || $0.status.selectable == (status == .unsaved)) &&
                (categories.isEmpty || categories.contains($0.category)) &&
                (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search))
        }
    }
}

extension GroupFileRecord {
    public var category: FileCategory { .classify(filename: name) }
}
