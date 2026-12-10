/// A piece of a date string, as ``DateParser`` reads it: a run of digits, a run of letters, or one other character.
/// Spaces separate tokens and are not kept.
enum DateToken: Equatable {
    case number(String)
    case word(String)
    case symbol(UInt8)

    /// The tokens of `text`, lowercased.
    static func tokens(_ text: String) -> [DateToken] {
        let bytes = Array(text.utf8).map(ASCII.lowercased)
        var tokens: [DateToken] = []
        var position = 0
        while position < bytes.count {
            let byte = bytes[position]
            if ASCII.isWhitespace(byte) {
                position += 1
                continue
            }
            if let meridiem = dottedMeridiem(bytes, at: position) {
                tokens.append(.word(meridiem))
                position += 4
                continue
            }
            let end = runEnd(bytes, from: position)
            let text = TextScanning.text(bytes[position..<end])
            if ASCII.isDigit(byte) {
                tokens.append(.number(text))
            } else if ASCII.isLetter(byte) {
                tokens.append(.word(text))
            } else {
                tokens.append(.symbol(byte))
            }
            position = end
        }
        return tokens
    }

    /// `am` or `pm` when `a.m.` or `p.m.` starts at `position`, as Ruby's `Date._parse` reads them; `nil` otherwise.
    private static func dottedMeridiem(_ bytes: [UInt8], at position: Int) -> String? {
        guard position + 3 < bytes.count, bytes[position + 1] == ASCII.dot, bytes[position + 2] == UInt8(ascii: "m"),
            bytes[position + 3] == ASCII.dot
        else {
            return nil
        }
        switch bytes[position] {
        case UInt8(ascii: "a"): return "am"
        case UInt8(ascii: "p"): return "pm"
        default: return nil
        }
    }

    private static func runEnd(_ bytes: [UInt8], from start: Int) -> Int {
        let first = bytes[start]
        let sameKind: (UInt8) -> Bool
        if ASCII.isDigit(first) {
            sameKind = ASCII.isDigit
        } else if ASCII.isLetter(first) {
            sameKind = ASCII.isLetter
        } else {
            return start + 1
        }
        return bytes[start...].firstIndex { !sameKind($0) } ?? bytes.count
    }

    /// The digits of a number token, or `nil`.
    var digits: String? {
        guard case .number(let digits) = self else {
            return nil
        }
        return digits
    }

    /// The letters of a word token, or `nil`.
    var word: String? {
        guard case .word(let word) = self else {
            return nil
        }
        return word
    }
}
