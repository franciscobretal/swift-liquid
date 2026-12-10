import Liquid

/// A JSON reader that keeps the order of object keys, as Ruby's hashes do, for the Golden Liquid data: tests such
/// as `first of a hash` depend on it, and `JSONDecoder` does not keep it.
struct OrderedJSON {
    private struct Malformed: Error {}

    private let bytes: [UInt8]
    private var position = 0
    private var depth = 0

    /// The value `text` holds.
    static func parse(_ text: String) throws -> LiquidValue {
        var reader = OrderedJSON(bytes: Array(text.utf8))
        return try reader.value()
    }

    private init(bytes: [UInt8]) {
        self.bytes = bytes
    }

    private mutating func value() throws -> LiquidValue {
        skipWhitespace()
        guard position < bytes.count else {
            throw Malformed()
        }
        switch bytes[position] {
        case UInt8(ascii: "{"): return .object(try nested { try $0.object() })
        case UInt8(ascii: "["): return .array(try nested { try $0.array() })
        case UInt8(ascii: "\""): return .string(try string())
        case UInt8(ascii: "t"): return try literal("true", .bool(true))
        case UInt8(ascii: "f"): return try literal("false", .bool(false))
        case UInt8(ascii: "n"): return try literal("null", .null)
        default: return try number()
        }
    }

    /// Reads an object or array one level deeper, failing past `LiquidValue.defaultMaxDecodingDepth` levels, as
    /// decoding a `LiquidValue` does, so a malformed file cannot exhaust the stack.
    private mutating func nested<Value>(_ read: (inout OrderedJSON) throws -> Value) throws -> Value {
        guard depth < LiquidValue.defaultMaxDecodingDepth else {
            throw Malformed()
        }
        depth += 1
        defer { depth -= 1 }
        return try read(&self)
    }

    private mutating func object() throws -> LiquidObject {
        var object = LiquidObject()
        position += 1
        while try !closes(UInt8(ascii: "}"), afterFirst: object.isEmpty) {
            skipWhitespace()
            let key = try string()
            try expect(UInt8(ascii: ":"))
            object[key] = try value()
        }
        return object
    }

    private mutating func array() throws -> [LiquidValue] {
        var elements: [LiquidValue] = []
        position += 1
        while try !closes(UInt8(ascii: "]"), afterFirst: elements.isEmpty) {
            elements.append(try value())
        }
        return elements
    }

    /// Consumes the closing bracket and returns `true`, or consumes the comma before the next member.
    private mutating func closes(_ bracket: UInt8, afterFirst isFirst: Bool) throws -> Bool {
        skipWhitespace()
        guard position < bytes.count else {
            throw Malformed()
        }
        if bytes[position] == bracket {
            position += 1
            return true
        }
        if !isFirst {
            try expect(UInt8(ascii: ","))
        }
        return false
    }

    private mutating func string() throws -> String {
        try expect(UInt8(ascii: "\""))
        var scalars = String.UnicodeScalarView()
        var pending: [UInt8] = []
        while position < bytes.count, bytes[position] != UInt8(ascii: "\"") {
            guard bytes[position] == UInt8(ascii: "\\") else {
                pending.append(bytes[position])
                position += 1
                continue
            }
            scalars.append(contentsOf: String(decoding: pending, as: UTF8.self).unicodeScalars)
            pending = []
            scalars.append(try escape())
        }
        try expect(UInt8(ascii: "\""))
        scalars.append(contentsOf: String(decoding: pending, as: UTF8.self).unicodeScalars)
        return String(scalars)
    }

    private mutating func escape() throws -> Unicode.Scalar {
        position += 1
        guard position < bytes.count else {
            throw Malformed()
        }
        let marker = bytes[position]
        position += 1
        switch marker {
        case UInt8(ascii: "n"): return "\n"
        case UInt8(ascii: "t"): return "\t"
        case UInt8(ascii: "r"): return "\r"
        case UInt8(ascii: "b"): return "\u{08}"
        case UInt8(ascii: "f"): return "\u{0C}"
        case UInt8(ascii: "u"): return try unicodeEscape()
        default: return Unicode.Scalar(marker)
        }
    }

    private mutating func unicodeEscape() throws -> Unicode.Scalar {
        let first = try hex4()
        guard (0xD800..<0xDC00).contains(first) else {
            return Unicode.Scalar(first) ?? "\u{FFFD}"
        }
        guard position + 2 <= bytes.count, bytes[position] == UInt8(ascii: "\\"),
            bytes[position + 1] == UInt8(ascii: "u")
        else {
            throw Malformed()
        }
        position += 2
        let second = try hex4()
        guard (0xDC00..<0xE000).contains(second) else {
            throw Malformed()
        }
        return Unicode.Scalar(0x10000 + ((first - 0xD800) << 10) + (second - 0xDC00)) ?? "\u{FFFD}"
    }

    private mutating func hex4() throws -> UInt32 {
        guard position + 4 <= bytes.count,
            let value = UInt32(String(decoding: bytes[position..<position + 4], as: UTF8.self), radix: 16)
        else {
            throw Malformed()
        }
        position += 4
        return value
    }

    private mutating func number() throws -> LiquidValue {
        let start = position
        while position < bytes.count, "+-0123456789.eE".utf8.contains(bytes[position]) {
            position += 1
        }
        let text = String(decoding: bytes[start..<position], as: UTF8.self)
        if let integer = Int(text) {
            return .int(integer)
        }
        guard let double = Double(text) else {
            throw Malformed()
        }
        return .double(double)
    }

    private mutating func literal(_ word: String, _ value: LiquidValue) throws -> LiquidValue {
        let end = position + word.utf8.count
        guard end <= bytes.count, bytes[position..<end].elementsEqual(word.utf8) else {
            throw Malformed()
        }
        position = end
        return value
    }

    private mutating func expect(_ byte: UInt8) throws {
        skipWhitespace()
        guard position < bytes.count, bytes[position] == byte else {
            throw Malformed()
        }
        position += 1
    }

    private mutating func skipWhitespace() {
        while position < bytes.count, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[position]) {
            position += 1
        }
    }
}
