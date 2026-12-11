extension ExpressionParser {
    /// `expression := identifier lookups | [expression] lookups | string | number | (expression..expression)`.
    mutating func parseExpression() throws -> Expression {
        try enterNesting()
        defer { exitNesting() }
        switch current.kind {
        case .identifier: return try parseIdentifierExpression()
        case .openSquare: return try parseBracketedPath()
        case .string: return parseString()
        case .integer, .float: return try parseNumber()
        case .openRound: return try parseRange()
        default: throw unexpected(expecting: "an expression")
        }
    }

    private mutating func parseIdentifierExpression() throws -> Expression {
        let token = current
        advance()
        let lookups = try parseLookups()
        if lookups.isEmpty, let literal = LiteralKeyword.expression(token.range, in: context.source) {
            return literal
        }
        return .path(VariablePath(root: .key(Name(context.text(token.range))), lookups: lookups))
    }

    private mutating func parseBracketedPath() throws -> Expression {
        advance()
        let root = try parseExpression()
        try consume(.closeSquare, "']'")
        return .path(VariablePath(root: PathSegment(root), lookups: try parseLookups()))
    }

    private mutating func parseLookups() throws -> [PathSegment] {
        var lookups: [PathSegment] = []
        while let segment = try parseLookup() {
            lookups.append(segment)
        }
        return lookups
    }

    private mutating func parseLookup() throws -> PathSegment? {
        switch current.kind {
        case .dot:
            advance()
            return .dot(try consumeIdentifier())
        case .openSquare:
            advance()
            let key = try parseExpression()
            try consume(.closeSquare, "']'")
            return PathSegment(key)
        default:
            return nil
        }
    }

    private mutating func parseString() -> Expression {
        let content = (current.start + 1)..<(current.end - 1)
        advance()
        return .literal(.string(context.text(content)))
    }

    private mutating func parseNumber() throws -> Expression {
        let token = current
        advance()
        let value = NumberLiteral.parse(context.source[token.range])
        guard let value else {
            throw ParseFailure.syntax("Invalid number '\(context.text(token.range))'", at: token.start)
        }
        return .literal(value)
    }

    private mutating func parseRange() throws -> Expression {
        advance()
        let lower = try parseExpression()
        try consume(.dotDot, "'..'")
        let upper = try parseExpression()
        try consume(.closeRound, "')'")
        return .range(lower: lower, upper: upper)
    }
}
