/// A small deterministic random generator (SplitMix64), so every fuzz run explores the same cases.
struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}

/// Builds random templates from Liquid's own vocabulary, so most of them get past the lexer.
enum RandomTemplates {
    static let pieces = [
        "{{", "}}", "{%", "%}", "{%-", "-%}", "{{-", "-}}", " ", "\n", "a", "b.c", "[0]", "['k']", "|", ":", ",", "..",
        "(", ")", "'s'", "\"d\"", "1", "-2", "3.5", "==", "!=", "<", ">=", "contains", "and", "or", "if", "elsif",
        "else",
        "endif", "unless", "endunless", "case", "when", "endcase", "for", "in", "endfor", "limit:", "offset:",
        "continue",
        "reversed", "tablerow", "endtablerow", "cols:", "capture", "endcapture", "assign", "=", "echo", "cycle",
        "increment",
        "decrement", "break", "raw", "endraw", "comment", "endcomment", "doc", "enddoc", "liquid", "#", "render",
        "include",
        "with", "as", "ifchanged", "endifchanged", "upcase", "nope", "empty", "blank", "nil", "true", "é", "\u{0}", "{",
        "}",
        "%", "-", "[", "]", "'", "\"", "@", "\t",
    ]

    static func template(_ generator: inout SplitMix64, length: Int) -> String {
        (0..<length).map { _ in pieces[Int(generator.next() % UInt64(pieces.count))] }.joined()
    }

    static func bytes(_ generator: inout SplitMix64, length: Int) -> String {
        let bytes = (0..<length).map { _ in UInt8(truncatingIfNeeded: generator.next()) }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// `source` with a few random insertions, deletions and replacements of pieces.
    static func mutate(_ source: String, _ generator: inout SplitMix64) -> String {
        var characters = Array(source)
        for _ in 0..<(1 + Int(generator.next() % 4)) where !characters.isEmpty {
            let index = Int(generator.next() % UInt64(characters.count))
            let piece = Array(pieces[Int(generator.next() % UInt64(pieces.count))])
            switch generator.next() % 3 {
            case 0: characters.insert(contentsOf: piece, at: index)
            case 1: characters.remove(at: index)
            default: characters.replaceSubrange(index...index, with: piece)
            }
        }
        return String(characters)
    }
}
