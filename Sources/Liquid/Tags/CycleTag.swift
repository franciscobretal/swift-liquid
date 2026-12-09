extension Parser {
    /// `cycle value, value` or `cycle group: value, value`, read by Shopify's lax regexes in lax and warn modes when
    /// the strict grammar rejects it.
    func parseCycle(_ head: TagHead) throws -> ParsedNode {
        var strict = expressionParser(head)
        let cycle = try context.withLaxFallback(
            strict: { try strict.parseCycle(head) }, lax: { try laxParser(head).cycle() })
        return ParsedNode(
            node: .cycle(CycleNode(group: cycle.group, values: cycle.values, sourceOffset: head.offset)), isBlank: false
        )
    }
}

extension ExpressionParser {
    /// Shopify's strict `cycle`: `(expression :)? expression (, expression)*`.
    mutating func parseCycle(_ head: TagHead) throws -> (group: Expression?, values: [Expression]) {
        guard current.kind != .end else {
            let message = "Syntax Error in 'cycle' - Valid syntax: cycle [name :] var [, var2, var3 ...]"
            throw ParseFailure.syntax(message, at: head.offset)
        }
        let first = try parseExpression()
        var group: Expression?
        var values = [first]
        if current.kind == .colon {
            advance()
            group = first
            values = [try parseExpression()]
        }
        while current.kind == .comma {
            advance()
            values.append(try parseExpression())
        }
        try expectEnd()
        return (group, values)
    }
}

extension Renderer {
    /// `cycle`: writes the next of its values, keeping its position under its group, or under its values when it has
    /// no group.
    func renderCycle(_ node: CycleNode) throws {
        try enter(node.sourceOffset)
        let key = try node.group.map { CycleKey.group(try evaluate($0)) } ?? .values(node.values)
        let position = state.cycles[key] ?? 0
        if node.values.indices.contains(position) {
            try writeValue(try evaluate(node.values[position]))
        }
        state.cycles[key] = position + 1 < node.values.count ? position + 1 : 0
    }
}
