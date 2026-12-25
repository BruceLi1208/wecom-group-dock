import Foundation

struct FileSizeRange: Equatable {
    let minBytes: Int64
    let maxBytes: Int64
    let estimate: Int64
    let decimalEstimate: Int64
    func contains(_ bytes: Int64) -> Bool { (minBytes...maxBytes).contains(bytes) }
}

enum FileSizeParser {
    static func parse(_ text: String) -> FileSizeRange? {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard let split = raw.firstIndex(where: { $0.isLetter }) else { return nil }
        let unit = String(raw[split...])
        let number = raw[..<split].trimmingCharacters(in: .whitespaces)
        guard let exponent = ["B":0, "K":1, "KB":1, "M":2, "MB":2, "G":3, "GB":3, "T":4, "TB":4][unit],
              number.range(of: #"^\d+(\.\d+)?$"#, options: .regularExpression) != nil,
              let value = Double(number), value.isFinite else { return nil }
        let digits = number.split(separator: ".")
        let delta = exponent == 0 ? 0 : (digits.count == 2 ? 0.5 * pow(10, -Double(digits[1].count)) : 1)
        let decimal = pow(1000.0, Double(exponent)), binary = pow(1024.0, Double(exponent))
        let high = ceil((value + delta) * binary)
        guard high < Double(Int64.max) else { return nil }
        return FileSizeRange(minBytes: Int64(max(0, floor((value - delta) * decimal))),
                             maxBytes: Int64(high), estimate: Int64((value * binary).rounded()),
                             decimalEstimate: Int64((value * decimal).rounded()))
    }

    static func isFormattedSize(_ text: String) -> Bool { parse(text) != nil }
}
