extension ExpressionParser {
    /// `comparison ((and | or) comparison)*`, kept flat; see ``Condition``.
    mutating func parseCondition() throws -> Condition {
        let first = try parseComparison()
        var rest: [ConditionLink] = []
        while let logicalOperator = currentLogicalOperator() {
            advance()
            rest.append(ConditionLink(logicalOperator: logicalOperator, comparison: try parseComparison()))
        }
        return Condition(first: first, rest: rest)
    }

    private func currentLogicalOperator() -> LogicalOperator? {
        if isIdentifier(Keyword.and) {
            return .and
        }
        return isIdentifier(Keyword.or) ? .or : nil
    }

    private mutating func parseComparison() throws -> Comparison {
        let left = try parseExpression()
        guard case .comparison(let comparisonOperator) = current.kind else {
            return .value(left)
        }
        advance()
        return .binary(left, comparisonOperator, try parseExpression())
    }
}
