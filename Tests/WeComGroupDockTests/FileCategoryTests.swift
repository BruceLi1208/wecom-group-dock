import Foundation
@testable import WeComGroupDockCore

enum FileCategoryTests {
    static func classify() throws {
        let cases: [(String, FileCategory)] = [
            (" 课件.v2.PpTx\n", .ppt), ("演示.key", .ppt), ("notes.WPS", .word), ("A.Pages", .word),
            ("报告.PDF", .pdf), ("data.csv", .excel), ("A.XLSX", .excel), ("封面.HEIC", .image),
            ("a.tar.gz", .archive), ("Movie.mKv", .media), ("audio.FLAC", .media), ("main.swift", .text),
            ("code.ipynb ", .text), ("unknown.dat", .other), ("README", .other), ("", .other)
        ]
        for (file, category) in cases { try check(FileCategory.classify(filename: file) == category) }
    }

    static var files: [GroupFileRecord] {
        ["X.pdf", "中文.docx", "X.ppt", "X.PPTX", "Z", "Y.pdf"].enumerated().map { i, name in
            let id = FileID(group: 1, md5: "cloud:\(i)", name: name)
            let binding = BindingRecord(id: id, size: 0, timestamp: Date(), source: .autoCrawl)
            return GroupFileRecord(binding: binding, cache: nil, status: i == 2 ? .saved([URL(fileURLWithPath: #filePath)]) : .unsavedCloud(conflict: false))
        }
    }

    static func counts() throws {
        let counts = FileCategory.availableCategories(in: files)
        try check(counts.map(\.category) == [.ppt, .word, .pdf, .other])
        try check(counts.map(\.count) == [2, 1, 2, 1])
        try check(FileCategory.availableCategories(in: []).isEmpty)
    }

    static func toggle() throws {
        let available: Set<FileCategory> = [.word, .ppt, .pdf]
        let one = FileCategory.ppt.toggling(in: [], available: available)
        let two = FileCategory.word.toggling(in: one, available: available)
        try check(one == [.ppt] && two == [.ppt, .word])
        try check(FileCategory.ppt.toggling(in: one, available: available).isEmpty)
        try check(FileCategory.pdf.toggling(in: two, available: available).isEmpty)
        try check(FileCategory.ppt.toggling(in: two, available: []) == [.word])
        try check(FileCategory.word.toggling(in: two, available: [.ppt, .pdf]) == [.ppt])
    }

    static func filters() throws {
        func names(_ categories: Set<FileCategory>, _ status: FileStatusFilter = .all, _ query: String = "") -> [String] {
            FileCategory.filter(files, query: query, status: status, categories: categories).map(\.name)
        }
        try check(names([]) == files.map(\.name))
        try check(names([.ppt]) == ["X.ppt", "X.PPTX"])
        try check(names([.ppt, .word]) == ["中文.docx", "X.ppt", "X.PPTX"])
        try check(names([.ppt, .word], .unsaved, "x.p") == ["X.PPTX"])
        try check(names([], .saved) == ["X.ppt"])
        try check(names([.word], .unsaved, "中文") == ["中文.docx"])
        try check(names([.word], .saved).isEmpty)
    }
}
