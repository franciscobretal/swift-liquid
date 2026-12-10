extension PartialReference {
    /// A keyword argument a partial receives, `name: value`.
    public struct Argument: Sendable, Hashable {
        /// The name the partial reads the argument by.
        public let name: String
        /// The value passed.
        public let value: ExpressionSummary
    }
}
