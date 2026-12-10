extension ExpressionSummary {
    /// The kind of an expression.
    ///
    /// New cases may be added in 0.x releases: a `switch` over this enum outside the library needs a `default`
    /// branch.
    public enum Kind: Sendable, Hashable {
        /// A literal: a string, a number, `true`, `false` or `nil`.
        case literal(LiquidValue)
        /// A variable and the keys read from it.
        case variable(VariableLookup)
        /// A range `(lower..upper)`, and its bounds.
        indirect case range(lower: ExpressionSummary, upper: ExpressionSummary)
        /// The `empty` literal.
        case empty
        /// The `blank` literal.
        case blank
        /// A condition, such as the one `if` tests: comparisons joined by `and` and `or`.
        case condition
    }
}
