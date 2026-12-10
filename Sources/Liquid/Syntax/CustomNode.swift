/// A node a custom tag or block produced, where its tag is, and what its parser handed out.
package struct CustomNode: Sendable {
    /// The tag's name.
    package let name: String
    /// The host's node.
    package let node: any LiquidNode
    /// The offset of the tag, where its errors are located.
    package let sourceOffset: Int
    /// Every expression the tag's parsers returned, in the order they were read, for analysis.
    package let expressions: [LiquidExpression]
    /// The block's bodies, the first one and then each clause's, in order; empty for a tag without a body.
    package let bodies: [LiquidBody]
    /// The block's clauses, in order: the tag that opens each body after the first.
    package let clauses: [CustomClause]
}
