import Liquid

/// A compact, deterministic text form of a syntax tree, so unit and fuzz tests can state the tree they expect in one
/// line. End-to-end tests do not use it: they test through the public API only.
package enum ASTDump {
    /// The nodes of a template, separated by spaces.
    package static func template(_ template: Template) -> String {
        nodes(template.nodes)
    }

    /// Nodes separated by spaces.
    package static func nodes(_ nodes: [Node]) -> String {
        nodes.map(node).joined(separator: " ")
    }

    /// One node.
    package static func node(_ node: Node) -> String {
        switch node {
        case .text(let text, _): "\"\(text)\""
        case .output(let output): "{{\(filtered(output.value))}}"
        case .echo(let output): "echo(\(filtered(output.value)))"
        case .assign(let assign): "assign(\(assign.name) = \(filtered(assign.value)))"
        case .capture(let capture): "capture(\(capture.name)){\(nodes(capture.body))}"
        case .if(let conditional): "if" + branches(conditional)
        case .unless(let conditional): "unless" + branches(conditional)
        case .case(let caseNode):
            "case(\(expression(caseNode.subject))){\(caseNode.blocks.map(caseBlock).joined(separator: " "))}"
        case .for(let forNode): forLoop(forNode)
        case .break: "break"
        case .continue: "continue"
        case .cycle(let cycle): "cycle(\(cycle.group.map { expression($0) + ": " } ?? "")\(list(cycle.values)))"
        case .tablerow(let row): tablerow(row)
        case .increment(let counter): "increment(\(counter.name))"
        case .decrement(let counter): "decrement(\(counter.name))"
        case .liquid(let body, _): "liquid{\(nodes(body))}"
        case .raw(let text, _): "raw(\"\(text)\")"
        case .render(let partial): "render(\(partialNode(partial)))"
        case .include(let partial): "include(\(partialNode(partial)))"
        case .ifchanged(let body, _): "ifchanged{\(nodes(body))}"
        case .custom(let custom): "custom(\(type(of: custom.node)))"
        }
    }

    /// An expression.
    package static func expression(_ expression: Expression) -> String {
        switch expression {
        case .literal(let value): literal(value)
        case .empty: "empty"
        case .blank: "blank"
        case .range(let lower, let upper): "(\(self.expression(lower))..\(self.expression(upper)))"
        case .path(let path): ([root(path.root)] + path.lookups.map(lookup)).joined()
        }
    }

    /// A condition.
    package static func condition(_ condition: Condition) -> String {
        ([comparison(condition.first)]
            + condition.rest.map { ($0.logicalOperator == .and ? "and " : "or ") + comparison($0.comparison) })
            .joined(separator: " ")
    }

    /// An expression and its filters.
    package static func filtered(_ value: FilteredExpression) -> String {
        ([expression(value.expression)] + value.filters.map(filter)).joined(separator: " | ")
    }

    private static func filter(_ call: FilterCall) -> String {
        let name = call.filter.isUndefined ? "!\(call.filter.name)" : call.filter.name
        let arguments = call.positional.map(expression) + call.keyword.map(keyword)
        return arguments.isEmpty ? name : "\(name): \(arguments.joined(separator: ", "))"
    }

    private static func keyword(_ argument: KeywordArgument) -> String {
        "\(argument.name): \(expression(argument.value))"
    }

    private static func list(_ expressions: [Expression]) -> String {
        expressions.map(expression).joined(separator: ", ")
    }

    private static func literal(_ value: LiquidValue) -> String {
        switch value {
        case .null: "nil"
        case .bool(let bool): "\(bool)"
        case .int(let int): "\(int)"
        case .double(let double): "\(double)"
        case .string(let string): "\"\(string)\""
        default: "\(value)"
        }
    }

    private static func root(_ segment: PathSegment) -> String {
        guard case .key(let key) = segment else {
            return lookup(segment)
        }
        return key.text
    }

    private static func lookup(_ segment: PathSegment) -> String {
        switch segment {
        case .key(let key), .command(let key): ".\(key)"
        case .index(let index): "[\(index)]"
        case .expression(let key): "[\(expression(key))]"
        }
    }

    private static func comparison(_ comparison: Comparison) -> String {
        switch comparison {
        case .value(let value): expression(value)
        case .binary(let left, let op, let right): "\(expression(left)) \(symbol(op)) \(expression(right))"
        }
    }

    private static func symbol(_ op: ComparisonOperator) -> String {
        switch op {
        case .equal: "=="
        case .notEqual: "!="
        case .lessThan: "<"
        case .greaterThan: ">"
        case .lessThanOrEqual: "<="
        case .greaterThanOrEqual: ">="
        case .contains: "contains"
        case .unknown(let spelling): "?\(spelling)"
        }
    }

    private static func branches(_ node: ConditionalNode) -> String {
        node.branches.map { branch in
            let head = branch.condition.map { "(\(condition($0)))" } ?? "else"
            return "\(head){\(nodes(branch.body))}"
        }.joined()
    }

    private static func caseBlock(_ block: CaseBlock) -> String {
        switch block {
        case .when(let values, let body, _): "when(\(list(values))){\(nodes(body))}"
        case .otherwise(let body, _): "else{\(nodes(body))}"
        }
    }

    private static func forLoop(_ node: ForNode) -> String {
        var head = "\(node.variable) in \(expression(node.collection))"
        if node.reversed { head += " reversed" }
        if let limit = node.limit { head += " limit: \(expression(limit))" }
        switch node.offset {
        case .continue: head += " offset: continue"
        case .expression(let offset): head += " offset: \(expression(offset))"
        case nil: break
        }
        let elseBody = node.elseBody.map { "else{\(nodes($0))}" } ?? ""
        return "for(\(head)){\(nodes(node.body))}\(elseBody)"
    }

    private static func tablerow(_ node: TablerowNode) -> String {
        var head = "\(node.variable) in \(expression(node.collection))"
        if let columns = node.columns { head += " cols: \(expression(columns))" }
        if let limit = node.limit { head += " limit: \(expression(limit))" }
        if let offset = node.offset { head += " offset: \(expression(offset))" }
        return "tablerow(\(head)){\(nodes(node.body))}"
    }

    private static func partialNode(_ node: PartialNode) -> String {
        var parts: [String] = []
        switch node.name {
        case .literal(let name): parts.append("'\(name)'")
        case .dynamic(let name): parts.append(expression(name))
        }
        switch node.binding {
        case .with(let value): parts.append("with \(expression(value))")
        case .for(let value): parts.append("for \(expression(value))")
        case nil: break
        }
        if let alias = node.alias { parts.append("as \(alias)") }
        parts += node.arguments.map(keyword)
        return parts.joined(separator: " ")
    }
}
