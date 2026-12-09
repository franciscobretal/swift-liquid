/// `{% case subject %}` with its `when` and `else` blocks.
package struct CaseNode: Sendable {
    /// The value compared with each `when`.
    package let subject: Expression
    /// The blocks in source order. As in Shopify, every `when` that matches renders, and an `else` renders when no
    /// `when` before it matched.
    package let blocks: [CaseBlock]
    /// The offset of the tag.
    package let sourceOffset: Int
}
