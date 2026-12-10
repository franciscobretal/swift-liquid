extension PartialReference {
    /// How a partial receives a value under its own name: the `as` alias, or the last part of the partial's name.
    public enum Binding: Sendable, Hashable {
        /// `with value`: the partial renders once with the value.
        case with(ExpressionSummary)
        /// `for collection`: the partial renders once for each element.
        case `for`(ExpressionSummary)
    }
}
