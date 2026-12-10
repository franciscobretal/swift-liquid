/// A node of the syntax tree produced by a custom tag or block: what it renders.
///
/// The parser keeps the node a ``LiquidTag`` returns in the template's syntax tree, and the renderer calls
/// ``render(into:)`` each time it reaches it. Nodes are immutable and `Sendable`, because one template renders from
/// many tasks at once: anything that changes during a render belongs in the ``RenderContext``, its variables or its
/// registers.
///
/// ```swift
/// struct ShoutNode: LiquidNode {
///     let value: LiquidExpression
///
///     func render(into context: inout RenderContext) throws {
///         guard case .string(let text) = try context.evaluate(value) else {
///             return
///         }
///         try context.write(.string(text.uppercased()))
///     }
/// }
/// ```
public protocol LiquidNode: Sendable {
    /// Renders the node.
    ///
    /// Everything the node reads and writes goes through `context`, which counts it against the render's limits.
    /// An error thrown here fails the render: a ``LiquidError`` without a location gets the tag's location, and any
    /// other error becomes a ``LiquidError/Kind/render`` error at the tag.
    ///
    /// - Parameter context: The render the node is part of.
    /// - Throws: ``LiquidError`` when a limit is reached or the node cannot render, or any error of your own.
    func render(into context: inout RenderContext) throws

    /// Tells template analysis what the node reads, assigns and renders.
    ///
    /// Analysis cannot run a node, so it asks the node instead. The default, which most nodes keep, reads every
    /// expression the tag's ``TagParser`` returned and analyzes every body with no variables of its own:
    /// ``NodeAnalysis/analyzeRecordedParts()``. Implement it to add what only the node knows, such as a variable it
    /// assigns or the variables it renders a body with. Whatever it leaves out is still analyzed after it, so an
    /// implementation can add meaning but cannot hide part of the template. <doc:Analysis> has the details.
    ///
    /// - Parameter analysis: The analysis of this occurrence of the tag.
    func analyze(into analysis: inout NodeAnalysis)
}

extension LiquidNode {
    /// Reads every expression the tag's parsers returned and analyzes every body with no variables of its own.
    ///
    /// - Parameter analysis: The analysis of this occurrence of the tag.
    public func analyze(into analysis: inout NodeAnalysis) {
        analysis.analyzeRecordedParts()
    }
}
