extension ExpressionParser {
    /// `expression (| name (: argument (, argument)*)?)*`, to the end of the markup. Empty markup is `nil`.
    mutating func parseFilteredExpressionToEnd() throws -> FilteredExpression {
        guard current.kind != .end else {
            return FilteredExpression(expression: .literal(.null))
        }
        let expression = try parseExpression()
        let filters = try parseFilters()
        try expectEnd()
        return FilteredExpression(expression: expression, filters: filters)
    }

    mutating func parseFilters() throws -> [FilterCall] {
        var filters: [FilterCall] = []
        while current.kind == .pipe {
            advance()
            filters.append(try parseFilterCall())
        }
        return filters
    }

    private mutating func parseFilterCall() throws -> FilterCall {
        guard current.kind == .identifier else {
            throw unexpected(expecting: "a filter name")
        }
        let name = current.range
        let filter = try context.resolveFilter(named: name)
        advance()
        var positional: [Expression] = []
        var keyword: [KeywordArgument] = []
        if current.kind == .colon {
            advance()
            try parseFilterArguments(positional: &positional, keyword: &keyword)
        }
        return FilterCall(filter: filter, positional: positional, keyword: keyword, sourceOffset: name.lowerBound)
    }

    private mutating func parseFilterArguments(
        positional: inout [Expression],
        keyword: inout [KeywordArgument]
    ) throws {
        try parseFilterArgument(positional: &positional, keyword: &keyword)
        while current.kind == .comma {
            advance()
            try parseFilterArgument(positional: &positional, keyword: &keyword)
        }
    }

    private mutating func parseFilterArgument(
        positional: inout [Expression],
        keyword: inout [KeywordArgument]
    ) throws {
        if let argument = try parseKeywordArgument() {
            keyword.append(argument)
        } else {
            positional.append(try parseExpression())
        }
    }

    /// `name: expression`, or `nil` when the next tokens are not a name followed by a colon.
    mutating func parseKeywordArgument() throws -> KeywordArgument? {
        guard current.kind == .identifier, peek().kind == .colon else {
            return nil
        }
        let name = context.text(current.range)
        advance()
        advance()
        return KeywordArgument(name: name, value: try parseExpression())
    }
}
