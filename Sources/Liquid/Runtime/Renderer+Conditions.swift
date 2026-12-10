extension Renderer {
    /// Whether `condition` holds. `and` and `or` group to the right with no precedence, as in Shopify, so reading
    /// from the left, `and` stops at a false comparison and `or` at a true one.
    mutating func holds(_ condition: Condition) throws -> Bool {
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

    private mutating func holds(_ comparison: Comparison) throws -> Bool {
        switch comparison {
        case .value(let expression): return try evaluate(expression).resolvedForOutput.isTruthy
        case .binary(let left, let comparison, let right): return try compare(left, comparison, right)
        }
    }

    private mutating func compare(_ left: Expression, _ comparison: ComparisonOperator, _ right: Expression) throws
        -> Bool
    {
        switch comparison {
        case .equal: return try equal(left, right)
        case .notEqual: return try !equal(left, right)
        case .contains: return try contains(left, right)
        case .unknown(let spelling): return try unknownOperator(spelling, left, right)
        default: return try order(left, right).map { comparison.accepts($0) } ?? false
        }
    }

    /// An operator lax mode parsed but cannot apply: both sides are evaluated first, as Ruby evaluates them before it
    /// looks the operator up, so an error on either side is the one raised.
    private mutating func unknownOperator(_ spelling: String, _ left: Expression, _ right: Expression) throws -> Bool {
        _ = try evaluate(left)
        _ = try evaluate(right)
        throw failure(.argument, "Unknown operator \(spelling)")
    }

    /// Liquid's `==`, under which `empty` and `blank` on either side test the other side. Every comparison counts
    /// a point, and comparing arrays, objects or long strings counts one per element and the cost of the text.
    mutating func equal(_ left: Expression, _ right: Expression) throws -> Bool {
        switch (left, right) {
        case (.empty, .empty), (.empty, .blank), (.blank, .empty), (.blank, .blank):
            try countNode()
            return false
        case (.empty, let other), (let other, .empty):
            try countNode()
            return try evaluate(other).isLiquidEmpty
        case (.blank, let other), (let other, .blank):
            return try isBlank(try evaluate(other))
        default:
            return try equal(try evaluate(left), try evaluate(right))
        }
    }

    /// Whether two values are equal, charged for the work.
    mutating func equal(_ left: LiquidValue, _ right: LiquidValue) throws -> Bool {
        let start = state.remainingScore
        var budget = start
        let result = try traversing { try left.liquidEquals(right, budget: &budget) }
        try charge(spending: budget, from: start)
        return result
    }

    private mutating func isBlank(_ value: LiquidValue) throws -> Bool {
        try charge(1 + LiquidValue.textCost(value.stringValue?.utf8.count ?? 0))
        return value.isLiquidBlank
    }

    /// `contains`. Shopify reads `empty` and `blank` as their text, which is empty, on the right of a string, so a
    /// string contains them; anything else contains neither, and neither contains anything.
    private mutating func contains(_ left: Expression, _ right: Expression) throws -> Bool {
        switch (left, right) {
        case (.empty, _), (.blank, _):
            try countNode()
            return false
        case (_, .empty), (_, .blank):
            try countNode()
            return try evaluate(left).resolvedForOutput.stringValue != nil
        default:
            return try contains(try evaluate(left), try evaluate(right))
        }
    }

    private mutating func contains(_ container: LiquidValue, _ element: LiquidValue) throws -> Bool {
        let start = state.remainingScore
        var budget = start
        let result = try traversing { try container.liquidContains(element, budget: &budget) }
        try charge(spending: budget, from: start)
        return result
    }

    /// Runs a walk over values, turning a value nested too deeply into a render error located here.
    private mutating func traversing(_ walk: () throws -> Bool) throws -> Bool {
        do {
            return try walk()
        } catch let failure as ValueTraversalFailure {
            throw self.failure(.render, failure.message)
        }
    }

    private mutating func order(_ left: Expression, _ right: Expression) throws -> LiquidValue.Order? {
        try countNode()
        guard !left.isMethodLiteral, !right.isMethodLiteral else {
            return nil
        }
        let leftValue = try evaluate(left)
        let rightValue = try evaluate(right)
        let shorter = min(leftValue.stringValue?.utf8.count ?? 0, rightValue.stringValue?.utf8.count ?? 0)
        try charge(LiquidValue.textCost(shorter))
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
