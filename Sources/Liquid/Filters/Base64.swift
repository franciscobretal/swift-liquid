/// Base64 as RFC 4648 defines it, with padding, strict about what it decodes.
enum Base64 {
    /// The standard alphabet.
    static let standard = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".utf8)
    /// The URL- and filename-safe alphabet.
    static let urlSafe = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_".utf8)

    private static let padding = UInt8(ascii: "=")

    /// `bytes` encoded with `alphabet`, padded to a multiple of four.
    static func encode(_ bytes: [UInt8], alphabet: [UInt8]) -> [UInt8] {
        var encoded: [UInt8] = []
        encoded.reserveCapacity((bytes.count + 2) / 3 * 4)
        var start = 0
        while start < bytes.count {
            let chunk = bytes[start..<min(start + 3, bytes.count)]
            let value = chunk.enumerated().reduce(0) { $0 | Int($1.element) << (16 - 8 * $1.offset) }
            for index in 0..<4 {
                encoded.append(index <= chunk.count ? alphabet[(value >> (18 - 6 * index)) & 0x3F] : padding)
            }
            start += 3
        }
        return encoded
    }

    /// `text` decoded, or `nil` when it is not what Ruby's `strict_decode64` accepts: a multiple of four characters
    /// of the alphabet, with at most two `=` of padding, and no bits set in what the padding leaves over. With
    /// `urlSafe`, `-` and `_` are read as `+` and `/` are, and both pairs are accepted, as `urlsafe_decode64` does.
    ///
    /// Four characters are decoded at a time through a table, into an array reserved at its final size.
    static func decode(_ text: String.UTF8View, urlSafe: Bool) -> [UInt8]? {
        guard text.count % 4 == 0 else {
            return nil
        }
        let table = urlSafe ? urlSafeTable : standardTable
        var bytes: [UInt8] = []
        bytes.reserveCapacity(text.count / 4 * 3)
        var group: [UInt8] = []
        group.reserveCapacity(4)
        var index = text.startIndex
        while index < text.endIndex {
            group.removeAll(keepingCapacity: true)
            for _ in 0..<4 {
                group.append(text[index])
                index = text.index(after: index)
            }
            guard decodeGroup(group, table, isLast: index == text.endIndex, into: &bytes) else {
                return nil
            }
        }
        return bytes
    }

    /// Decodes four characters, the last group of the text being allowed `=` padding.
    private static func decodeGroup(_ group: [UInt8], _ table: [UInt8], isLast: Bool, into bytes: inout [UInt8]) -> Bool
    {
        let padding = isLast ? group.reversed().prefix { $0 == Self.padding }.count : 0
        guard padding <= 2 else {
            return false
        }
        var value = 0
        for (position, character) in group.prefix(4 - padding).enumerated() {
            let sextet = table[Int(character)]
            guard sextet != invalid else {
                return false
            }
            value |= Int(sextet) << (18 - 6 * position)
        }
        guard value & ((1 << (8 * padding)) - 1) == 0 else {
            return false
        }
        for position in 0..<(3 - padding) {
            bytes.append(UInt8(truncatingIfNeeded: value >> (16 - 8 * position)))
        }
        return true
    }

    /// Ruby's `urlsafe_decode64` padding: text without a trailing `=` is padded to a multiple of four.
    static func padded(_ text: String) -> String {
        guard text.utf8.last != padding, text.utf8.count % 4 != 0 else {
            return text
        }
        return text + String(repeating: "=", count: 4 - text.utf8.count % 4)
    }

    private static let invalid: UInt8 = 0xFF

    private static let standardTable = decodingTable(standard)

    private static let urlSafeTable: [UInt8] = {
        var table = decodingTable(urlSafe)
        table[Int(UInt8(ascii: "+"))] = 62
        table[Int(UInt8(ascii: "/"))] = 63
        return table
    }()

    private static func decodingTable(_ alphabet: [UInt8]) -> [UInt8] {
        var table = [UInt8](repeating: invalid, count: 256)
        for (value, character) in alphabet.enumerated() {
            table[Int(character)] = UInt8(value)
        }
        return table
    }
}
