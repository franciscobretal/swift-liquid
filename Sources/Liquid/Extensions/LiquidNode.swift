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
}
