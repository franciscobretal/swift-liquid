import Testing

@testable import Liquid

/// Templates hold one `Node` per text run, output and tag, so the size of the common cases is the size of a parsed
/// template. Block tags are boxed to keep it small.
@Suite("Node layout")
struct NodeLayoutTests {
    @Test func nodesStayCompact() {
        #expect(MemoryLayout<Node>.stride <= 64)
        #expect(MemoryLayout<Expression>.size <= 40)
    }
}
