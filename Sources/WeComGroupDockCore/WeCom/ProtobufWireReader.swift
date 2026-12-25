import Foundation

struct ProtobufWireReader {
    let bytes: Data
    private var cursor: Int
    init(_ bytes: Data) {
        self.bytes = bytes
        cursor = bytes.startIndex
    }

    static let malformed = DockError("企微会话快照格式异常，稍后请重试。")

    private mutating func integer() throws -> UInt64 {
        var value: UInt64 = 0
        for shift in stride(from: 0, through: 63, by: 7) {
            guard cursor < bytes.endIndex else { throw Self.malformed }
            let byte = bytes[cursor]
            cursor += 1
            if shift == 63 && byte > 1 { throw Self.malformed }
            value |= UInt64(byte & 127) << shift
            if byte < 128 { return value }
        }
        throw Self.malformed
    }

    private mutating func take(_ length: UInt64) throws -> Data {
        guard length <= UInt64(bytes.endIndex - cursor) else { throw Self.malformed }
        let start = cursor
        cursor += Int(length)
        return bytes[start..<cursor]
    }

    struct Field {
        let number: UInt64
        var value: UInt64?
        var data: Data?
        var text: String? { data.flatMap { String(data: $0, encoding: .utf8) } }
    }

    mutating func next() throws -> Field? {
        guard cursor < bytes.endIndex else { return nil }
        let key = try integer()
        guard key >= 8, key <= UInt32.max else { throw Self.malformed }
        var field = Field(number: key >> 3)
        switch key & 7 {
        case 0: field.value = try integer()
        case 1: _ = try take(8)
        case 2: field.data = try take(integer())
        case 5: _ = try take(4)
        default: throw Self.malformed
        }
        return field
    }
}
