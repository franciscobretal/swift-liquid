extension LiquidValue {
    /// The integer Shopify's `Utils.to_integer` reads from the value, as `for` reads `limit` and `offset`: an integer
    /// as it is, or the value's text read by Ruby's `Integer()` (surrounding whitespace, a sign, underscores and the
    /// `0x`, `0b`, `0o` and `0` prefixes allowed). A double is not an integer, because its text, such as `2.5` or
    /// `2.0`, is not one; neither is anything else, nor a string whose integer does not fit an `Int`.
    package var strictInteger: Int? {
        switch resolvedForOutput {
        case .int(let value): return value
        case .string(let text), .safe(let text):
            guard let (value, isClamped) = RubyInteger.parse(text), !isClamped else {
                return nil
            }
            return value
        default: return nil
        }
    }

    /// The integer Ruby's `to_i` reads from the value, as `tablerow` reads `cols`, `limit` and `offset`: an integer
    /// as it is, a finite double truncated towards zero, `nil` as `0`, and a string's leading digits, or `0`.
    /// Anything else has no `to_i`, and is not an integer.
    ///
    /// - Returns: The integer, or `nil` when the value has none or it does not fit an `Int`.
    package var truncatedInteger: Int? {
        switch resolvedForOutput {
        case .double(let value): return Int(exactly: value.rounded(.towardZero))
        case let other: return other.rangeBound
        }
    }

    /// The integer a range bound is read as when the range is evaluated as it renders: an integer as it is, `nil`
    /// as `0`, and a string as Ruby's `to_i` reads it (the leading digits, or `0`). A double, or any other value,
    /// is read by `Integer()` as ``strictInteger`` reads it, which a double's text never satisfies.
    ///
    /// - Returns: The integer, or `nil` when the value cannot be one or its digits overflow an `Int`.
    package var rangeBound: Int? {
        switch resolvedForOutput {
        case .int(let value): return value
        case .null: return 0
        case .string(let text), .safe(let text): return RubyInteger.leading(text)
        default: return nil
        }
    }
}
