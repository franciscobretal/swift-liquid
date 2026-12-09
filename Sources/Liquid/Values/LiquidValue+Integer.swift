extension LiquidValue {
    /// The integer Shopify's `Utils.to_integer` reads from the value, as `for` and `tablerow` read `limit`, `offset`
    /// and `cols`: an integer, a double truncated towards zero, or a string holding only an integer (surrounding
    /// whitespace allowed). Anything else is not an integer.
    package var strictInteger: Int? {
        switch resolvedForOutput {
        case .int(let value): return value
        case .double(let value): return Int(exactly: value.rounded(.towardZero))
        case .string(let text), .safe(let text):
            let bytes = Array(text.utf8)
            let start = bytes.firstIndex { !ASCII.isWhitespace($0) } ?? bytes.endIndex
            let end = bytes.lastIndex { !ASCII.isWhitespace($0) }.map { $0 + 1 } ?? start
            return NumberLiteral.integer(bytes[start..<max(start, end)].dropLeadingPlus)
        default: return nil
        }
    }

    /// The integer a range bound is read as: an integer as it is, `nil` as `0`, and a string as Ruby's `to_i` reads
    /// it (the leading digits, or `0`). A double or any other value is not an integer.
    ///
    /// - Returns: The integer, or `nil` when the value cannot be one or its digits overflow an `Int`.
    package var rangeBound: Int? {
        switch resolvedForOutput {
        case .int(let value): return value
        case .null: return 0
        case .string(let text), .safe(let text): return Self.leadingInteger(Array(text.utf8))
        default: return nil
        }
    }

    private static func leadingInteger(_ bytes: [UInt8]) -> Int? {
        let start = bytes.firstIndex { !ASCII.isWhitespace($0) } ?? bytes.endIndex
        var end = start
        if end < bytes.endIndex, bytes[end] == ASCII.dash || bytes[end] == ASCII.plus {
            end += 1
        }
        let digitsStart = end
        while end < bytes.endIndex, ASCII.isDigit(bytes[end]) {
            end += 1
        }
        guard end > digitsStart else {
            return 0
        }
        return NumberLiteral.integer(bytes[start..<end].dropLeadingPlus)
    }
}

extension ArraySlice<UInt8> {
    /// The bytes without a leading `+`, which `NumberLiteral` does not read.
    fileprivate var dropLeadingPlus: ArraySlice<UInt8> {
        first == ASCII.plus ? dropFirst() : self
    }
}
