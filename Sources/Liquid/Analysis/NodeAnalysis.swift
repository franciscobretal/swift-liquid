/// What a custom node tells template analysis, in ``LiquidNode/analyze(into:)``: the expressions it reads, the
/// variables it assigns and the bodies it renders, in the order it does them.
///
/// Order matters as it does when rendering: a variable assigned before a body is local inside it, and one read
/// before it is assigned is a global. A node that renders a body with variables of its own, through
/// ``RenderContext/render(_:with:)``, analyzes it with the same names, so that reads of them inside are local:
///
/// ```swift
/// struct CountdownNode: LiquidNode {
///     let start: LiquidExpression
///     let body: LiquidBody
///
///     func render(into context: inout RenderContext) throws {
///         guard case .int(let start) = try context.evaluate(start), start > 0 else {
///             return
///         }
///         for remaining in (1...start).reversed() {
///             guard try context.renderIteration(body, with: ["remaining": .int(remaining)]) else { break }
///         }
///     }
///
///     func analyze(into analysis: inout NodeAnalysis) {
///         analysis.read(start)
///         analysis.analyze(body, with: ["remaining"])
///     }
/// }
/// ```
///
/// Whatever the node leaves out, an expression its tag's parsers returned that it does not read or a body it does
/// not analyze, is analyzed after it as ``analyzeRecordedParts()`` would, so that no part of a template escapes
/// analysis.
public struct NodeAnalysis {
    private let custom: CustomNode
    private(set) var items: [WalkItem] = []
    private var readExpressions: Set<Int> = []
    private var analyzedBodies: Set<Int> = []

    init(_ custom: CustomNode) {
        self.custom = custom
    }

    /// Reads the variables of `expression`, as ``RenderContext/evaluate(_:)`` would.
    ///
    /// - Parameter expression: An expression the tag's ``TagParser`` returned.
    public mutating func read(_ expression: LiquidExpression) {
        readExpressions.insert(expression.index)
        items.append(.action(.read(ExpressionSource(expression), offset: custom.sourceOffset)))
    }

    /// Assigns `name` in the template's outermost scope, as ``RenderContext/assign(_:to:)`` does, so that later
    /// reads of it are local.
    ///
    /// - Parameter name: The variable's name.
    public mutating func assign(_ name: String) {
        items.append(.action(.assign(name)))
    }

    /// Analyzes `body` in a scope holding `variables`, as ``RenderContext/render(_:with:)`` renders it.
    ///
    /// - Parameters:
    ///   - body: A body of the block: ``TagParser/body`` or a clause's.
    ///   - variables: The names of the variables the node renders the body with.
    public mutating func analyze(_ body: LiquidBody, with variables: [String] = []) {
        analyzedBodies.insert(body.index)
        let nodes = body.nodes.walkItems
        guard !variables.isEmpty else {
            items += nodes
            return
        }
        items += [.action(.pushScope(variables))] + nodes + [.action(.popScope)]
    }

    /// Reads every expression the tag's parsers returned, in the order they were read, then analyzes every body in
    /// order, with no variables of its own: what a node that does not implement ``LiquidNode/analyze(into:)`` gets.
    public mutating func analyzeRecordedParts() {
        custom.expressions.forEach { read($0) }
        custom.bodies.forEach { analyze($0) }
    }

    /// What the node asked for, then what it left out.
    mutating func finish() -> [WalkItem] {
        for expression in custom.expressions where !readExpressions.contains(expression.index) {
            read(expression)
        }
        for body in custom.bodies where !analyzedBodies.contains(body.index) {
            analyze(body)
        }
        return items
    }
}
