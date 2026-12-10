extension PartialReference {
    /// The tag that names a partial.
    public enum Kind: Sendable, Hashable {
        /// `render`: the partial renders in a scope of its own, holding its arguments and the globals.
        case render
        /// `include`: the partial renders in the caller's scope.
        case include
    }
}
