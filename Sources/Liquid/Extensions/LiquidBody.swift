/// The parsed body of a ``LiquidBlock``, or of one of its clauses, which its node renders with
/// ``RenderContext/render(_:with:)``.
///
/// A body is an immutable `Sendable` value: keep it in the block's node.
public struct LiquidBody: Sendable {
    /// The nodes of the body, in order.
    let nodes: [Node]

    init(nodes: [Node] = []) {
        self.nodes = nodes
    }

    /// Whether the body holds nothing at all, not even text.
    public var isEmpty: Bool {
        nodes.isEmpty
    }
}
