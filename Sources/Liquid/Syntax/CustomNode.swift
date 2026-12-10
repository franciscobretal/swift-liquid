/// A node a custom tag or block produced, and where its tag is.
package struct CustomNode: Sendable {
    /// The host's node.
    package let node: any LiquidNode
    /// The offset of the tag, where its errors are located.
    package let sourceOffset: Int
}
