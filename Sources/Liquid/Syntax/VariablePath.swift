/// A variable and the lookups after it, as in `user.address["city"]`.
package struct VariablePath: Sendable, Hashable {
    /// The variable read first. A name for `user`, or an expression for `[key]` at the start of a path.
    package let root: PathSegment
    /// The lookups applied in order. `size`, `first` and `last` are ordinary keys, resolved when rendering.
    package let lookups: [PathSegment]

    init(root: PathSegment, lookups: [PathSegment] = []) {
        self.root = root
        self.lookups = lookups
    }
}
