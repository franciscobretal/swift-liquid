/// A block of a ``CaseNode``.
package enum CaseBlock: Sendable {
    /// `{% when a, b or c %}`: renders when the subject equals any value. `offset` is the offset of the `when` tag.
    case when([Expression], body: [Node], offset: Int)
    /// `{% else %}`, and the offset of the tag.
    case otherwise([Node], offset: Int)
}
