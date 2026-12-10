/// The parsed body of a ``LiquidBlock``, or of one of its clauses, which its node renders with
/// ``RenderContext/render(_:with:)``.
///
/// A body is an immutable `Sendable` value: keep it in the block's node.
public struct LiquidBody: Sendable {
    /// The nodes of the body, in order.
    let nodes: [Node]
    /// The body's position in its block: 0 for the first body, then one per clause. Analysis uses it to tell which
    /// bodies a node's ``LiquidNode/analyze(into:)`` analyzed.
    let index: Int

    init(nodes: [Node] = [], index: Int = 0) {
        self.nodes = nodes
        self.index = index
    }

    /// Whether the body holds nothing at all, not even text.
    public var isEmpty: Bool {
        nodes.isEmpty
    }
}
