/// A loop ready to run: what it visits, where its state is, and the body it renders per element.
struct LoopRun {
    /// The elements visited.
    let segment: LoopSegment
    /// The loop's position on ``RenderState/loops``.
    let loopIndex: Int
    /// The variable each element is set to.
    let variable: String
    /// The body rendered per element.
    let body: [Node]
    /// Whether each element renders as a `tablerow` cell.
    let isTablerow: Bool
    /// The offset of the loop's tag, where an iteration past the limit is reported.
    let sourceOffset: Int
}
