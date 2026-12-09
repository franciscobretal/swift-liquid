extension Renderer {
    /// Whether `condition` holds. `and` and `or` group to the right with no precedence, as in Shopify, so reading
    /// from the left, `and` stops at a false comparison and `or` at a true one.
    func holds(_ condition: Condition) throws -> Bool {
        var result = try holds(condition.first)
        for link in condition.rest {
            switch link.logicalOperator {
            case .and where !result: return false
            case .or where result: return true
            default: result = try holds(link.comparison)
            }
        }
        return result
    }

    private func holds(_ comparison: Comparison) throws -> Bool {
        switch comparison {
        case .value(let expression): return try evaluate(expression).resolvedForOutput.isTruthy
        case .binary(let left, let comparison, let right): return try compare(left, comparison, right)
        }
    }

    private func compare(_ left: Expression, _ comparison: ComparisonOperator, _ right: Expression) throws -> Bool {
        switch comparison {
        case .equal: return try equal(left, right)
        case .notEqual: return try !equal(left, right)
        case .contains:
            guard !left.isMethodLiteral, !right.isMethodLiteral else {
                return false
            }
            return try evaluate(left).liquidContains(try evaluate(right))
        default:
            return try order(left, right).map { comparison.accepts($0) } ?? false
        }
    }

    /// Liquid's `==`, under which `empty` and `blank` on either side test the other side.
    func equal(_ left: Expression, _ right: Expression) throws -> Bool {
        switch (left, right) {
        case (.empty, .empty), (.empty, .blank), (.blank, .empty), (.blank, .blank): return false
        case (.empty, let other), (let other, .empty): return try evaluate(other).isLiquidEmpty
        case (.blank, let other), (let other, .blank): return try evaluate(other).isLiquidBlank
        default: return try evaluate(left).liquidEquals(try evaluate(right))
        }
    }

    private func order(_ left: Expression, _ right: Expression) throws -> LiquidValue.Order? {
        guard !left.isMethodLiteral, !right.isMethodLiteral else {
            return nil
        }
        let leftValue = try evaluate(left)
        let rightValue = try evaluate(right)
        do {
            return try leftValue.liquidOrder(comparedTo: rightValue)
        } catch let failure as ComparisonFailure {
            throw self.failure(.argument, failure.message)
        }
    }
}

extension Expression {
    /// Whether this is `empty` or `blank`, which only `==` and `!=` give a meaning to.
    fileprivate var isMethodLiteral: Bool {
        switch self {
        case .empty, .blank: true
        default: false
        }
    }
}

extension ComparisonOperator {
    /// Whether an ordering comparison holds for two values in `order`.
    fileprivate func accepts(_ order: LiquidValue.Order) -> Bool {
        switch (self, order) {
        case (.lessThan, .ascending), (.greaterThan, .descending): true
        case (.lessThanOrEqual, .ascending), (.lessThanOrEqual, .same): true
        case (.greaterThanOrEqual, .descending), (.greaterThanOrEqual, .same): true
        default: false
        }
    }
}
