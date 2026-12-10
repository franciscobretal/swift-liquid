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
        case .for(let node): node.variable
        case .tablerow(let node): node.variable
        case .render(let node), .include(let node): node.alias
        default: nil
        }
    }

    /// The expressions the node itself evaluates, in the order it evaluates them.
    var expressions: [ExpressionSource] {
        switch self {
        case .output(let node), .echo(let node): [.filtered(node.value)]
        case .assign(let node): [.filtered(node.value)]
        case .if(let node), .unless(let node): node.branches.first?.condition.map { [.condition($0)] } ?? []
        case .case(let node): [.expression(node.subject)]
        case .for(let node): node.headerExpressions.map(ExpressionSource.expression)
        case .tablerow(let node):
            ([node.collection, node.columns, node.limit, node.offset] as [Expression?]).compactMap { $0 }.map(
                ExpressionSource.expression)
        case .cycle(let node): ([node.group].compactMap { $0 } + node.values).map(ExpressionSource.expression)
        case .render(let node), .include(let node): node.expressions.map(ExpressionSource.expression)
        case .custom(let custom): custom.expressions.map(ExpressionSource.init)
        default: []
        }
    }

    /// What a walk visits inside the node, with the scope changes analysis makes there.
    var children: [WalkItem] {
        switch self {
        case .liquid(let nodes, _), .ifchanged(let nodes, _): nodes.walkItems
        case .increment(let node), .decrement(let node): [.action(.count(node.name, offset: node.sourceOffset))]
        case .assign(let node): [.action(.assign(node.name))]
        case .capture(let node): node.body.walkItems + [.action(.assign(node.name))]
        case .if(let node), .unless(let node): node.children
        case .case(let node): node.blocks.map { .element(.clause($0.clause)) }
        case .for(let node): node.children
        case .tablerow(let node):
            [.action(.pushScope([node.variable, "tablerowloop"]))] + node.body.walkItems + [.action(.popScope)]
        case .custom(let custom): custom.children
        default: []
        }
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
        return (branches.first?.body.walkItems ?? []) + clauses.map { .element(.clause($0)) }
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
    fileprivate var headerExpressions: [Expression] {
        var expressions = [collection]
        if let limit {
            expressions.append(limit)
        }
        if case .expression(let offset)? = offset {
            expressions.append(offset)
        }
        return expressions
    }

    fileprivate var children: [WalkItem] {
        let loop: [WalkItem] = [.action(.pushScope([variable, "forloop"]))] + body.walkItems + [.action(.popScope)]
        guard let elseBody else {
            return loop
        }
        let otherwise = SyntaxClause(name: "else", sourceOffset: elseOffset, expressions: [], body: elseBody)
        return loop + [.element(.clause(otherwise))]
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
    /// The first body, then a clause for each body after it.
    fileprivate var children: [WalkItem] {
        guard let first = bodies.first else {
            return []
        }
        let clauses = zip(self.clauses, bodies.dropFirst()).map { clause, body in
            WalkItem.element(
                .clause(
                    SyntaxClause(
                        name: clause.name, sourceOffset: clause.sourceOffset, expressions: [], body: body.nodes)))
        }
        return first.nodes.walkItems + clauses
    }
}
