extension SyntaxNode {
    /// What a node of the syntax tree is.
    ///
    /// New cases may be added in 0.x releases: a `switch` over this enum outside the library needs a `default`
    /// branch.
    public enum Kind: Sendable, Hashable {
        /// Text written as it is.
        case text
        /// `{{ value | filters }}`.
        case output
        /// A tag, standard or custom, such as `{% if %}` or `{% echo %}`.
        case tag
        /// A clause that divides a block, such as `{% elsif %}`, `{% else %}`, `{% when %}` or a custom block's.
        case clause
    }
}
