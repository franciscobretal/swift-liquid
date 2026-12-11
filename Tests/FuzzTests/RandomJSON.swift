import LiquidTestSupport

/// Builds random JSON documents from the grammar's own pieces, and mutates them byte by byte.
enum RandomJSON {
    static let numbers = [
        "0", "-0", "7", "-42", "0.5", "-0.0", "1e3", "1E-2", "2.5e+10", "123456789012345678901234567890",
        "9223372036854775807", "-9223372036854775808", "9223372036854775808", "1.7976931348623157e308", "5e-324",
        "1e-400", "0.30000000000000004", "1e22", "1e23", "4.35", "100000000000000000000.0",
    ]
    static let stringPieces = [
        "", "a", "title", " ", "é", "日本", "😀", "\\n", "\\t", "\\\"", "\\\\", "\\/", "\\b", "\\f", "\\r", "\\u0041",
        "\\u00e9", "\\uD83D\\uDE00", "\\u0000", "\\u001f", "<b>", "'",
    ]
    /// Distinct keys that a few mutated bytes cannot turn into one another, since `JSONDecoder` does not keep the
    /// last of two equal keys as the reader does.
    static let keys = ["\"title\"", "\"price\"", "\"\"", "\"é\"", "\"vendor\"", "\"\\u0041BC\"", "\"日本\""]
    static let whitespace = ["", "", "", " ", "\n", "\t", "\r\n  "]
    static let mutations: [UInt8] = Array("[]{},:\"\\01-.e+utnfa \n".utf8) + [0x80, 0xC3, 0xED, 0xF0, 0xFF, 0x00, 0x1F]

    static func document(_ generator: inout SplitMix64, depth: Int = 0) -> String {
        space(&generator) + value(&generator, depth: depth) + space(&generator)
    }

    static func value(_ generator: inout SplitMix64, depth: Int) -> String {
        switch generator.next() % (depth < 4 ? 8 : 5) {
        case 0: return ["null", "true", "false"][Int(generator.next() % 3)]
        case 1, 2: return pick(numbers, &generator)
        case 3, 4: return string(&generator)
        case 5: return array(&generator, depth: depth)
        default: return object(&generator, depth: depth)
        }
    }

    static func string(_ generator: inout SplitMix64) -> String {
        "\"" + (0..<Int(generator.next() % 4)).map { _ in pick(stringPieces, &generator) }.joined() + "\""
    }

    static func array(_ generator: inout SplitMix64, depth: Int) -> String {
        let elements = (0..<Int(generator.next() % 4)).map { _ in document(&generator, depth: depth + 1) }
        return "[" + space(&generator) + elements.joined(separator: ",") + "]"
    }

    static func object(_ generator: inout SplitMix64, depth: Int) -> String {
        let chosen = keys.shuffled(using: &generator).prefix(Int(generator.next() % 5))
        let members = chosen.map { key in
            space(&generator) + key + space(&generator) + ":"
                + document(&generator, depth: depth + 1)
        }
        return "{" + space(&generator) + members.joined(separator: ",") + "}"
    }

    /// `bytes` with one to four bytes inserted, removed or replaced at random.
    static func mutate(_ bytes: [UInt8], _ generator: inout SplitMix64) -> [UInt8] {
        var bytes = bytes
        for _ in 0..<(1 + Int(generator.next() % 4)) {
            let position = Int(generator.next() % UInt64(bytes.count + 1))
            let byte = mutations[Int(generator.next() % UInt64(mutations.count))]
            switch (generator.next() % 3, position < bytes.count) {
            case (1, true): bytes.remove(at: position)
            case (2, true): bytes[position] = byte
            default: bytes.insert(byte, at: position)
            }
        }
        return bytes
    }

    private static func space(_ generator: inout SplitMix64) -> String {
        pick(whitespace, &generator)
    }

    private static func pick(_ choices: [String], _ generator: inout SplitMix64) -> String {
        choices[Int(generator.next() % UInt64(choices.count))]
    }
}
