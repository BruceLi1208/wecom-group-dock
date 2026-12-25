import Foundation
@testable import WeComGroupDockCore

enum SnapshotTests {
    static func varint(_ x: UInt64) -> Data {
        var n = x, data = Data()
        while n > 127 { data.append(UInt8(n & 127) | 128); n >>= 7 }
        data.append(UInt8(n))
        return data
    }
    static func number(_ field: UInt64, _ n: UInt64) -> Data { varint(field << 3) + varint(n) }
    static func bytes(_ field: UInt64, _ value: Data) -> Data {
        varint(field << 3 | 2) + varint(UInt64(value.count)) + value
    }
    static func frame(_ payload: Data) -> Data {
        var result = Data([32,0,0,0]) + Data(repeating: 65, count: 32)
        result += withUnsafeBytes(of: UInt32(payload.count).littleEndian) { Data($0) }
        return result + payload
    }
    static func chat(_ id: UInt64, _ type: UInt64? = 1, pinned: Bool = false,
                     name: String = "报告.pdf", kind: UInt64 = 15, time: UInt64 = 12) -> Data {
        var file = bytes(2, Data(name.utf8)) + number(4, 3)
        file += bytes(10, Data(repeating: 97, count: 32)) + bytes(44, Data("pdf".utf8))
        var last = number(1, 998) + number(4, id) + number(7, kind)
        last += number(8, 44) + bytes(10, file)
        var data = number(1, 11) + number(2, id) + bytes(3, Data("设计组".utf8))
        data += bytes(5, Data()) + bytes(5, Data()) + number(8, pinned ? 1 : 0)
        data += bytes(10, last) + number(18, time)
        if let type { data += number(12, type) }
        return bytes(1, data)
    }

    static func groups() throws {
        var payload = chat(.max, pinned: true) + chat(1) + chat(2, time: 55)
        for type: UInt64? in [0, 103, 3, 6, 7, 104, nil] { payload += chat(900, type) }
        let groups = try ConvSnapshotParser.parse(frame(payload))
        try check(groups.map(\.id) == [.max, 2, 1])
        try check(groups.first?.memberCount == 2 && groups.first?.name == "设计组")
        let file = groups.first?.attachment
        try check(file?.id.md5 == String(repeating: "a", count: 32) && file?.id.name == "报告.pdf")
        try check(file?.size == 3 && file?.timestamp.timeIntervalSince1970 == 44)
    }
    static func frames() throws {
        let valid = frame(chat(42))
        for i in valid.indices { try rejects { try ConvSnapshotParser.parse(valid.prefix(i)) } }
        try check(try ConvSnapshotParser.parse(Data([255, 0]) + valid).first?.id == 42)
        try rejects { try ConvSnapshotParser.parse(frame(Data(repeating: 255, count: 11))) }
        try rejects { try ConvSnapshotParser.parse(frame(Data([10]) + varint(UInt64.max))) }
    }
    static func ignored() throws {
        let groups = try ConvSnapshotParser.parse(frame(chat(1, kind: 13) + chat(2, name: "../bad")))
        try check(groups.count == 2 && groups.allSatisfy { $0.attachment == nil })
    }
}
