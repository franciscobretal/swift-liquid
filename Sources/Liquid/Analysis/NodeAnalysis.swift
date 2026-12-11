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
///
/// What is assigned inside a body is only possibly assigned after the node, since analysis cannot know that the
/// node renders the body. ``assign(_:)`` outside a body states that the node always assigns the variable: leave it
/// out for a variable the node may leave unset, so that reads of it stay global.
///
/// Analysis runs ``LiquidNode/analyze(into:)`` once for each occurrence of the tag in the template, and in every
/// partial analysis follows. It sees no values, only the node, so keep it to the steps above, in the order the node
/// renders: it must not loop over anything the template controls.
public struct NodeAnalysis {
    private let custom: CustomNode
    private(set) var items: [WalkItem] = []
    private var readExpressions: Set<Int> = []
    private var analyzedBodies: Set<Int> = []

    init(_ custom: CustomNode) {
        self.custom = custom
    }

    /// Reads the variables of `expression`, as ``RenderContext/evaluate(_:)`` would, located at the tag or clause
    /// it was read from.
    ///
    /// An expression this node's parsers did not return, or one already read, is ignored.
    ///
    /// - Parameter expression: An expression the tag's ``TagParser`` returned.
    public mutating func read(_ expression: LiquidExpression) {
        guard owns(expression), readExpressions.insert(expression.index).inserted else {
            return
        }
        items.append(.action(.read(ExpressionSource(expression), offset: expression.origin)))
    }

    /// Assigns `name` in the template's outermost scope, as ``RenderContext/assign(_:to:)`` does, so that later
    /// reads of it are local.
    ///
    /// - Parameter name: The variable's name, which the node assigns every time it renders.
    public mutating func assign(_ name: String) {
        items.append(.action(.assign(name)))
    }

    /// Analyzes `body` in a scope holding `variables`, as ``RenderContext/render(_:with:)`` renders it, as code that
    /// may run or not.
    ///
    /// A body of another node, or one already analyzed, is ignored.
    ///
    /// - Parameters:
    ///   - body: A body of the block: ``TagParser/body`` or a clause's.
    ///   - variables: The names of the variables the node renders the body with.
    public mutating func analyze(_ body: LiquidBody, with variables: [String] = []) {
        guard owns(body), analyzedBodies.insert(body.index).inserted else {
            return
        }
        let nodes = body.nodes.walkItems
        let scoped = variables.isEmpty ? nodes : [.action(.pushScope(variables))] + nodes + [.action(.popScope)]
        items += WalkItem.possibly(scoped)
    }

    /// Renders the partial `name` as ``RenderContext/renderPartial(named:with:)`` renders it, in an isolated scope
    /// that starts with `arguments` and `variables`.
    ///
    /// ```swift
    /// func analyze(into analysis: inout NodeAnalysis) {
    ///     analysis.renderPartial(named: "product-card", arguments: [("product", product)], variables: ["size"])
    /// }
    /// ```
    ///
    /// Each argument's expression is read where the node is, as ``read(_:)`` reads it, and listed with its name in
    /// the reference to the partial that ``TemplateAnalysis/partials`` lists, of kind
    /// ``PartialReference/Kind/render``, located at the tag. `variables` are the names of the other variables the
    /// node renders the partial with, such as a value it computes, which the partial reads as local. When analysis
    /// follows partials it follows this one as it follows a `render` partial.
    ///
    /// Pass a `nil` name for a partial whose name the node computes when it renders: the reference lists no name and,
    /// when analysis follows partials, the problems list ``AnalysisProblem/Kind/dynamicPartialName`` at the tag, as
    /// for `{% include handle %}`. Read the expressions the name is computed from with ``read(_:)`` first.
    /// ``LiquidExpression/literalValue`` tells a tag, when it parses, whether a name it read is a literal.
    ///
    /// An argument whose expression another node's parsers returned is not read or listed, but its name is still
    /// set in the partial's scope.
    ///
    /// - Parameters:
    ///   - name: The partial's name, as the node passes it to ``RenderContext/renderPartial(named:with:)``, or `nil`
    ///     when the node computes it.
    ///   - arguments: The variables the node passes whose values are expressions its tag's parsers returned, by
    ///     name, in the order the node evaluates them.
    ///   - variables: The names of the other variables the node passes.
    public mutating func renderPartial(
        named name: String?, arguments: [(name: String, value: LiquidExpression)] = [], variables: [String] = []
    ) {
        var listed: [PartialReference.Argument] = []
        for argument in arguments where owns(argument.value) {
            read(argument.value)
            listed.append(
                PartialReference.Argument(name: argument.name, value: ExpressionSource(argument.value).summary))
        }
        let names = Set(arguments.map(\.name) + variables)
        let partial = CustomPartial(name: name, arguments: listed, names: names, offset: custom.sourceOffset)
        items += [.action(.renderPartial(partial)), .action(.leavePartial)]
    }

    /// Reads every expression the tag's parsers returned, in the order they were read, then analyzes every body in
    /// order, with no variables of its own: what a node that does not implement ``LiquidNode/analyze(into:)`` gets.
    public mutating func analyzeRecordedParts() {
        custom.expressions.forEach { read($0) }
        custom.bodies.forEach { analyze($0) }
    }

    /// What the node asked for, then what it left out.
    mutating func finish() -> [WalkItem] {
        analyzeRecordedParts()
        return items
    }

    private func owns(_ expression: LiquidExpression) -> Bool {
        expression.owner === custom.owner && custom.expressions.indices.contains(expression.index)
    }

    private func owns(_ body: LiquidBody) -> Bool {
        body.owner === custom.owner && custom.bodies.indices.contains(body.index)
    }
}
