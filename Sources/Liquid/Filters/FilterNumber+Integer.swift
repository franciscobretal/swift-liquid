extension FilterNumber {
    /// Shopify's `Utils.to_integer`: an integer as it is, and a string read as Ruby's `Integer()` reads it, clamped
    /// to the nearest end of `Int` when it is too large.
    ///
    /// - Throws: ``FilterError/invalidInteger`` for any other value, as for `nil`, `2.5` or `"px"`.
    static func rubyInteger(_ value: LiquidValue) throws -> Int {
        switch value.resolvedForOutput {
        case .int(let number): return number
        case .string(let text), .safe(let text):
            guard let (number, _) = RubyInteger.parse(text) else {
                throw FilterError.invalidInteger
            }
            return number
        default: throw FilterError.invalidInteger
        }
    }
}
