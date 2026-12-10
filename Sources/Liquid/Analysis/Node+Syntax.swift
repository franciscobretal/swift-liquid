extension Node {
    /// The name of the tag, or `nil` for text and `{{ }}` output.
    var tagName: String? {
        switch self {
        case .text, .output: nil
        case .echo: "echo"
        case .increment: "increment"
        case .decrement: "decrement"
        case .break: "break"
        case .continue: "continue"
        case .raw: "raw"
        case .liquid: "liquid"
        case .ifchanged: "ifchanged"
        case .assign: "assign"
        case .capture: "capture"
        case .if: "if"
        case .unless: "unless"
        case .case: "case"
        case .for: "for"
        case .cycle: "cycle"
        case .tablerow: "tablerow"
        case .render: "render"
        case .include: "include"
        case .custom(let custom): custom.name
        }
    }

    var sourceOffset: Int {
        switch self {
        case .text(_, let offset), .raw(_, let offset), .liquid(_, let offset), .ifchanged(_, let offset): offset
        case .break(let offset), .continue(let offset): offset
        case .output(let node), .echo(let node): node.sourceOffset
        case .increment(let node), .decrement(let node): node.sourceOffset
        case .assign(let node): node.sourceOffset
        case .capture(let node): node.sourceOffset
        case .if(let node), .unless(let node): node.sourceOffset
        case .case(let node): node.sourceOffset
        case .for(let node): node.sourceOffset
        case .cycle(let node): node.sourceOffset
        case .tablerow(let node): node.sourceOffset
        case .render(let node), .include(let node): node.sourceOffset
        case .custom(let custom): custom.sourceOffset
        }
    }

    /// The variable the tag sets, when it names one.
    var variableName: String? {
        switch self {
        case .increment(let node), .decrement(let node): node.name
        case .assign(let node): node.name
        case .capture(let node): node.name
        case .for(let node): node.variable.text
        case .tablerow(let node): node.variable.text
        case .render(let node), .include(let node): node.alias
        default: nil
        }
    }

    /// The expressions the node itself evaluates, in the order it evaluates them, options included.
    var expressions: [ExpressionSource] {
        switch self {
        case .for(let node): ([node.collection] + node.options.map(\.value)).map(ExpressionSource.expression)
        case .tablerow(let node): ([node.collection] + node.options.map(\.value)).map(ExpressionSource.expression)
        case .cycle(let node): ([node.group].compactMap { $0 } + node.values).map(ExpressionSource.expression)
        default: positionalExpressions
        }
    }

    /// The expressions the node evaluates that are not named options.
    var positionalExpressions: [ExpressionSource] {
        switch self {
        case .output(let node), .echo(let node): [.filtered(node.value)]
        case .assign(let node): [.filtered(node.value)]
        case .if(let node), .unless(let node): node.branches.first?.condition.map { [.condition($0)] } ?? []
        case .case(let node): [.expression(node.subject)]
        case .for(let node): [.expression(node.collection)]
        case .tablerow(let node): [.expression(node.collection)]
        case .cycle(let node): node.values.map(ExpressionSource.expression)
        case .render(let node), .include(let node): node.expressions.map(ExpressionSource.expression)
        case .custom(let custom): custom.expressions(from: custom.sourceOffset)
        default: []
        }
    }

    /// The named options: `limit` and `offset` of `for`; `cols`, `limit` and `offset` of `tablerow`; the group of
    /// `cycle`.
    var options: [(name: String, value: Expression)] {
        switch self {
        case .for(let node): node.options
        case .tablerow(let node): node.options
        case .cycle(let node): node.group.map { [("group", $0)] } ?? []
        default: []
        }
    }

    /// The levels of nesting the renderer counts for the node's body.
    var nestingLevels: Int {
        switch self {
        case .liquid, .ifchanged, .capture, .if, .unless, .case, .for, .tablerow: 1
        case .custom(let custom): custom.bodies.isEmpty ? 0 : Renderer.customBodyNesting
        default: 0
        }
    }

    /// What a walk visits inside the node, with the scope changes analysis makes there.
    var children: [WalkItem] {
        switch self {
        case .liquid(let nodes, _): nodes.walkItems
        case .ifchanged(let nodes, _): WalkItem.possibly(nodes.walkItems)
        case .increment(let node), .decrement(let node): [.action(.count(node.name, offset: node.sourceOffset))]
        case .assign(let node): [.action(.assign(node.name))]
        case .capture(let node): node.body.walkItems + [.action(.assign(node.name))]
        case .if(let node), .unless(let node): node.children
        case .case(let node): node.children
        case .for(let node): node.children
        case .tablerow(let node):
            [.action(.pushScope([node.variable.text, "tablerowloop"]))] + WalkItem.possibly(node.body.walkItems)
                + [.action(.popScope)]
        case .custom(let custom): custom.children
        default: []
        }
    }
}

extension WalkItem {
    /// `items` as code that may run or not.
    static func possibly(_ items: [WalkItem]) -> [WalkItem] {
        [.action(.beginChoice)] + items + [.action(.endBranch), .action(.endChoice(exhaustive: false))]
    }
}

extension [Node] {
    var walkItems: [WalkItem] {
        map { .element(.node($0)) }
    }
}

extension ConditionalNode {
    fileprivate var children: [WalkItem] {
        let clauses = branches.dropFirst().map { branch in
            SyntaxClause(
                name: branch.condition == nil ? "else" : "elsif", sourceOffset: branch.sourceOffset,
                expressions: branch.condition.map { [.condition($0)] } ?? [], body: branch.body)
        }
        let first = (branches.first?.body.walkItems ?? []) + [.action(.endBranch)]
        let exhaustive = branches.contains { $0.condition == nil }
        return [.action(.beginChoice)] + first + clauses.map { .element(.clause($0)) }
            + [.action(.endChoice(exhaustive: exhaustive))]
    }
}

extension CaseNode {
    fileprivate var children: [WalkItem] {
        let exhaustive = blocks.contains {
            guard case .otherwise = $0 else {
                return false
            }
            return true
        }
        return [.action(.beginChoice)] + blocks.map { .element(.clause($0.clause)) }
            + [.action(.endChoice(exhaustive: exhaustive))]
    }
}

extension CaseBlock {
    fileprivate var clause: SyntaxClause {
        switch self {
        case .when(let values, let body, let offset):
            SyntaxClause(name: "when", sourceOffset: offset, expressions: values.map { .expression($0) }, body: body)
        case .otherwise(let body, let offset):
            SyntaxClause(name: "else", sourceOffset: offset, expressions: [], body: body)
        }
    }
}

extension ForNode {
    fileprivate var options: [(name: String, value: Expression)] {
        var options: [(name: String, value: Expression)] = []
        if let limit {
            options.append(("limit", limit))
        }
        if case .expression(let offset)? = offset {
            options.append(("offset", offset))
        }
        return options
    }

    /// The loop body in a scope of its own, which may run or not, then the `else` clause, which may run or not.
    fileprivate var children: [WalkItem] {
        let loop =
            [.action(.pushScope([variable.text, "forloop"]))] + WalkItem.possibly(body.walkItems) + [.action(.popScope)]
        guard let elseBody else {
            return loop
        }
        let otherwise = SyntaxClause(
            name: "else", sourceOffset: elseOffset, expressions: [], body: elseBody,
            suffix: [.action(.endBranch), .action(.endChoice(exhaustive: false))])
        return loop + [.action(.beginChoice), .element(.clause(otherwise))]
    }
}

extension TablerowNode {
    fileprivate var options: [(name: String, value: Expression)] {
        [("cols", columns), ("limit", limit), ("offset", offset)].compactMap { name, value in
            value.map { (name, $0) }
        }
    }
}

extension PartialNode {
    /// The computed name, then the bound value, then the arguments: what the caller evaluates.
    fileprivate var expressions: [Expression] {
        var expressions: [Expression] = []
        if case .dynamic(let name) = name {
            expressions.append(name)
        }
        switch binding {
        case .with(let value)?, .for(let value)?: expressions.append(value)
        case nil: break
        }
        return expressions + arguments.map(\.value)
    }
}

extension CustomNode {
    /// The expressions read from the markup of the tag or clause at `origin`.
    func expressions(from origin: Int) -> [ExpressionSource] {
        expressions.filter { $0.origin == origin }.map(ExpressionSource.init)
    }

    /// The first body, then a clause for each body after it.
    fileprivate var children: [WalkItem] {
        guard let first = bodies.first else {
            return []
        }
        let clauses = zip(self.clauses, bodies.dropFirst()).map { clause, body in
            let syntax = SyntaxClause(
                name: clause.name, sourceOffset: clause.sourceOffset,
                expressions: expressions(from: clause.sourceOffset),
                body: body.nodes, suffix: [])
            return WalkItem.element(.clause(syntax))
        }
        return first.nodes.walkItems + clauses
    }
}
