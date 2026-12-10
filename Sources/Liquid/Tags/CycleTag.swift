extension Parser {
    /// `cycle value, value` or `cycle group: value, value`, read in every mode by Shopify's lax regexes, as Shopify
    /// reads it in strict mode too; warn mode records what the strict grammar rejects.
    func parseCycle(_ head: TagHead) throws -> ParsedNode {
        var strict = expressionParser(head)
        let cycle = try context.withShopifyLaxReading(
            strict: { try strict.parseCycle(head) }, lax: { try laxParser(head).cycle() })
        return ParsedNode(
            node: .cycle(
                CycleNode(
                    group: cycle.group, values: cycle.values, literalKey: Self.literalKey(cycle),
                    sourceOffset: head.offset)),
            isBlank: false)
    }

    private static func literalKey(_ cycle: (group: Expression?, values: [Expression])) -> String? {
        guard cycle.group == nil else {
            return nil
        }
        var literals: [LiquidValue] = []
        for value in cycle.values {
            guard case .literal(let literal) = value else {
                return nil
            }
            literals.append(literal)
        }
        return try? RubyInspection.inspect(.array(literals))
    }
}

extension ExpressionParser {
    /// The strict grammar of `cycle`, Shopify's strict2 one, which only warn mode applies, for its warnings:
    /// `(expression :)? expression (, expression)* ,?`.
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
            guard current.kind != .end else {
                break
            }
            values.append(try parseExpression())
        }
        try expectEnd()
        return (group, values)
    }
}

extension Renderer {
    /// `cycle`: writes the next of its values, keeping its position under its group, or, without one, under its
    /// literal values or the tag itself, as Shopify does.
    func renderCycle(_ node: CycleNode) throws {
        try enter(node.sourceOffset)
        let key = try cycleKey(node)
        try chargeHashing(of: key)
        let position = state.registers.cycles[key] ?? 0
        if node.values.indices.contains(position) {
            try writeValue(try evaluate(node.values[position]))
        }
        state.registers.cycles[key] = position + 1 < node.values.count ? position + 1 : 0
    }

    /// Finding and storing a position hashes its key, which for a group or literal values is text as long as they
    /// are: 50,000 literal values made each run of the tag take almost a millisecond.
    private func chargeHashing(of key: CycleKey) throws {
        switch key {
        case .group(_, let text), .literals(let text): try charge(LiquidValue.textCost(text.utf8.count))
        case .tag: return
        }
    }

    private func cycleKey(_ node: CycleNode) throws -> CycleKey {
        if let group = node.group {
            let value = try evaluate(group).resolvedForOutput
            return .group(kind: value.kindNumber, text: try rubyString(value))
        }
        if let literals = node.literalKey {
            return .literals(literals)
        }
        return .tag(template: state.template.name, offset: node.sourceOffset)
    }
}

extension LiquidValue {
    /// A number for each case, so that values of different kinds with the same text are different keys.
    fileprivate var kindNumber: Int {
        switch self {
        case .null: 0
        case .bool: 1
        case .int: 2
        case .double: 3
        case .string, .safe: 4
        case .array: 5
        case .object: 6
        case .range: 7
        case .drop: 8
        }
    }
}
