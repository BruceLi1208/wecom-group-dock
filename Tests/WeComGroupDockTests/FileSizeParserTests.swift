import Foundation
@testable import WeComGroupDockCore

enum FileSizeParserTests {
    static func sizes() throws {
        for sample in ["229K", "34.8M", "111KB", "1.2 GB", "1.2GB", "850B", "36 K", "1.05MB", " 42 kb "] {
            try check(FileSizeParser.isFormattedSize(sample))
        }
        for invalid in ["昨日", "Tuesday 6:28 PM", "5.1.pdf", "file", "12/14", "-2K", "2", "K", "9.1.2M", "99999999999999999TB"] {
            try check(!FileSizeParser.isFormattedSize(invalid))
        }
        let kb = FileSizeParser.parse("229K"), mb = FileSizeParser.parse("34.8M")
        try check(kb?.contains(228000) == true && kb?.contains(230 * 1024) == true)
        try check(mb?.contains(34750000) == true && mb?.contains(36542873) == true)
        try check(FileSizeParser.parse("1.2GB")?.contains(1200000000) == true)
        try check(FileSizeParser.parse("850B")?.contains(849) == false)
    }
}
