/// Text read as Ruby reads integers: `Integer()`, which Shopify's `Utils.to_integer` uses for `for` arguments and the
/// integer arguments of filters, and `String#to_i`, which ranges and `tablerow` use.
///
/// Both read the string's UTF-8 view in place, without copying it, and read no more than its first
/// ``maxNumericBytes``.
enum RubyInteger {
    /// The most bytes of a string read as a number, by these and by the math filters. Ruby reads a string of any
    /// length; past 128 bytes, a number is all leading zeros, padding or digits that no longer change its value, and
    /// a template could otherwise make every coercion of a long string read all of it at no cost.
    static let maxNumericBytes = 128

    /// `text`, cut to its first ``maxNumericBytes`` when it is longer: the part of it read as a number.
    static func numericText(_ text: String) -> String {
        guard text.utf8.count > maxNumericBytes else {
            return text
        }
        return String(decoding: text.utf8.prefix(maxNumericBytes), as: UTF8.self)
    }

    /// The integer `text` holds, as Ruby's `Integer()` reads it: surrounding whitespace, a sign, single underscores
    /// between digits and the `0x`, `0b`, `0o`, `0d` and `0` prefixes; `nil` when it is not an integer, as `"2.5"`,
    /// `""` and `"px"` are not.
    ///
    /// - Returns: The integer, clamped to the nearest end of `Int` when it is too large, and whether it was clamped.
    static func parse(_ text: String) -> (value: Int, isClamped: Bool)? {
        let utf8 = numericText(text).utf8
        var start = utf8.startIndex
        var end = utf8.endIndex
        while start < end, ASCII.isWhitespace(utf8[start]) {
            start = utf8.index(after: start)
        }
        while start < end, ASCII.isWhitespace(utf8[utf8.index(before: end)]) {
            end = utf8.index(before: end)
        }
        let trimmed = utf8[start..<end]
        let negative = trimmed.first == ASCII.dash
        let unsigned = negative || trimmed.first == ASCII.plus ? trimmed.dropFirst() : trimmed
        let (radix, digits) = radixAndDigits(unsigned)
        guard let (magnitude, isClamped) = parseDigits(digits, radix: radix) else {
            return nil
        }
        guard negative else {
            return (magnitude, isClamped)
        }
        return magnitude == Int.max && isClamped ? (Int.min, true) : (-magnitude, false)
    }

    /// The integer at the start of `text`, as Ruby's `String#to_i` reads it: leading whitespace, a sign and decimal
    /// digits with single underscores between them, ignoring whatever follows; `0` when there are no digits.
    ///
    /// - Returns: The integer, or `nil` when it does not fit an `Int`.
    static func leading(_ text: String) -> Int? {
        let utf8 = numericText(text).utf8
        var index = utf8.startIndex
        while index < utf8.endIndex, ASCII.isWhitespace(utf8[index]) {
            index = utf8.index(after: index)
        }
        var negative = false
        if index < utf8.endIndex, utf8[index] == ASCII.dash || utf8[index] == ASCII.plus {
            negative = utf8[index] == ASCII.dash
            index = utf8.index(after: index)
        }
        var end = index
        while end < utf8.endIndex, ASCII.isDigit(utf8[end]) || isInnerUnderscore(utf8, at: end) {
            end = utf8.index(after: end)
        }
        let digits = utf8[index..<end]
        guard !digits.isEmpty else {
            return 0
        }
        guard let (magnitude, isClamped) = parseDigits(digits, radix: 10), !isClamped else {
            return negative && digits.elementsEqual(String(Int.min.magnitude).utf8) ? Int.min : nil
        }
        return negative ? -magnitude : magnitude
    }

    /// Whether the byte at `index` is an underscore with a digit on each side, which `to_i` reads through.
    private static func isInnerUnderscore(_ utf8: String.UTF8View, at index: String.UTF8View.Index) -> Bool {
        guard utf8[index] == UInt8(ascii: "_"), index > utf8.startIndex else {
            return false
        }
        let next = utf8.index(after: index)
        return next < utf8.endIndex && ASCII.isDigit(utf8[next]) && ASCII.isDigit(utf8[utf8.index(before: index)])
    }

    private static func radixAndDigits(_ bytes: Substring.UTF8View) -> (Int, Substring.UTF8View) {
        guard bytes.count > 1, bytes.first == UInt8(ascii: "0") else {
            return (10, bytes)
        }
        switch bytes[bytes.index(after: bytes.startIndex)] | 0x20 {
        case UInt8(ascii: "x"): return (16, bytes.dropFirst(2))
        case UInt8(ascii: "b"): return (2, bytes.dropFirst(2))
        case UInt8(ascii: "o"): return (8, bytes.dropFirst(2))
        case UInt8(ascii: "d"): return (10, bytes.dropFirst(2))
        default: return (8, bytes.dropFirst())
        }
    }

    /// The value of `digits` in `radix`, with single underscores allowed between digits, saturating at `Int.max`;
    /// `nil` when they are not all digits of that radix.
    private static func parseDigits(_ digits: Substring.UTF8View, radix: Int) -> (Int, Bool)? {
        guard let first = digits.first, first != UInt8(ascii: "_"), digits.last != UInt8(ascii: "_") else {
            return nil
        }
        var result = 0
        var isClamped = false
        var previousWasUnderscore = false
        for byte in digits {
            if byte == UInt8(ascii: "_") {
                guard !previousWasUnderscore else {
                    return nil
                }
                previousWasUnderscore = true
                continue
            }
            previousWasUnderscore = false
            guard let digit = ASCII.hexDigitValue(byte), digit < radix else {
                return nil
            }
            let (shifted, shiftOverflow) = result.multipliedReportingOverflow(by: radix)
            let (next, addOverflow) = shifted.addingReportingOverflow(digit)
            isClamped = isClamped || shiftOverflow || addOverflow
            result = isClamped ? Int.max : next
        }
        return (result, isClamped)
    }
}
