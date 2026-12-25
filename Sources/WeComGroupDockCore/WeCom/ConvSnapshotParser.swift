import Foundation

enum ConvSnapshotParser {
    static func parse(_ data: Data) throws -> [GroupChat] {
        func little(_ offset: Int) -> Int? {
            guard offset + 4 <= data.endIndex else { return nil }
            return data[offset..<(offset + 4)].reversed().reduce(0) { ($0 << 8) | Int($1) }
        }
        // A small prefix or padding can precede either length in minor versions.
        for base in data.indices.prefix(64) {
            guard let length = little(base), (1...128).contains(length),
                  base + 8 + length <= data.endIndex else { continue }
            let end = base + 4 + length
            guard data[(base+4)..<end].allSatisfy(\.isHex) else { continue }
            for offset in end...end+16 {
                guard let count = little(offset), count <= data.endIndex - offset - 4,
                      count > 0 || offset + 4 == data.endIndex else { continue }
                let payload = data[(offset+4)..<(offset+4+count)]
                if let groups = try? decode(payload) { return groups }
            }
        }
        throw ProtobufWireReader.malformed
    }

    static func decode(_ payload: Data) throws -> [GroupChat] {
        var root = ProtobufWireReader(payload)
        // In Mac 5.0 the root contact table follows the conversations.
        var contacts = [UInt64: String]()
        while let field = try root.next() {
            if field.number == 2, let bytes = field.data, let contact = try? person(bytes),
               let id = contact.id, let url = contact.url { contacts[id] = url }
        }
        root = ProtobufWireReader(payload)
        var groups = [UInt64: GroupChat]()
        var found = false
        while let field = try root.next() {
            guard field.number == 1, let data = field.data else { continue }
            found = true
            var conversation = ProtobufWireReader(data)
            var id: UInt64?, type: UInt64?, last: Data?
            var members = [Data](), icon: String?
            var name = "", pinned = false, active: UInt64 = 0
            while let item = try conversation.next() {
                switch item.number {
                case 2: id = item.value
                case 3: name = item.text ?? ""
                case 5: if let bytes = item.data { members.append(bytes) }
                case 15: if let bytes = item.data { icon = try? groupIcon(bytes) }
                case 8: pinned = item.value == 1
                case 10: last = item.data
                case 12: type = item.value
                case 18: active = item.value ?? 0
                default: break
                }
            }
            guard type == 1, let id else { continue }
            var urls = [String](), labels = [String]()
            for bytes in members {
                guard let member = try? person(bytes) else { continue }
                if labels.count < 9, let id = member.id { labels.append(String(id)) }
                if let url = member.url ?? member.id.flatMap({ contacts[$0] }) { urls.append(url) }
                if urls.count == 9 { break }
            }
            let date = Date(timeIntervalSince1970: Double(active))
            groups[id] = GroupChat(id: id, name: name.isEmpty ? "群聊 \(id)" : name,
                                   memberCount: members.count, isPinned: pinned, lastActiveAt: date,
                                   attachment: last.flatMap { try? attachment($0, id: id, fallback: date) },
                                   avatarURLs: urls, memberLabels: labels, groupIconURL: icon)
        }
        guard found || payload.isEmpty else { throw ProtobufWireReader.malformed }
        return groups.values.sorted {
            if $0.isPinned != $1.isPinned { return $0.isPinned }
            if $0.lastActiveAt != $1.lastActiveAt { return $0.lastActiveAt > $1.lastActiveAt }
            return $0.id < $1.id
        }
    }

    private static func person(_ data: Data) throws -> (id: UInt64?, url: String?) {
        var reader = ProtobufWireReader(data)
        var id: UInt64?, url: String?
        while let field = try reader.next() {
            if field.number == 1 { id = field.value }
            if field.number == 12 || field.number == 7, let text = field.text,
               AvatarSource.validated(text) != nil { url = text }
        }
        return (id, url)
    }

    private static func groupIcon(_ data: Data) throws -> String? {
        var reader = ProtobufWireReader(data)
        while let field = try reader.next() {
            if field.number == 18, let text = field.text, AvatarSource.validated(text) != nil { return text }
        }
        return nil
    }

    private static func attachment(_ data: Data, id: UInt64, fallback: Date) throws -> BindingRecord? {
        var message = ProtobufWireReader(data)
        var type: UInt64?, group: UInt64?, payload: Data?
        var date = fallback
        while let item = try message.next() {
            switch item.number {
            case 4: group = item.value
            case 7: type = item.value
            case 8: if let seconds = item.value { date = Date(timeIntervalSince1970: Double(seconds)) }
            case 10: payload = item.data
            default: break
            }
        }
        guard type == 15, group == nil || group == id, let payload else { return nil }
        var file = ProtobufWireReader(payload)
        var name: String?, md5: String?, size: Int64?
        while let item = try file.next() {
            switch item.number {
            case 2: name = item.text?.normalized
            case 4: size = item.value.flatMap(Int64.init(exactly:))
            case 10: md5 = item.text?.lowercased()
            default: break
            }
        }
        guard let name, name.safeName, let md5, md5.isMD5, let size else { return nil }
        return BindingRecord(id: FileID(group: id, md5: md5, name: name), size: size,
                             timestamp: date, source: .snapshot)
    }
}
