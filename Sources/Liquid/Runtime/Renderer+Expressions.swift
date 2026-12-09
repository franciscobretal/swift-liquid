extension Renderer {
    /// The value of `expression`. Its recursion is bounded by the expression's nesting, which the parser limits.
    func evaluate(_ expression: Expression) throws -> LiquidValue {
        guard case .path(let path) = expression else {
            return try evaluateOther(expression)
        }
        return try evaluate(path)
    }

    @inline(never)
    private func evaluateOther(_ expression: Expression) throws -> LiquidValue {
        switch expression {
        case .literal(let value): return value
        case .range(let lower, let upper): return .range(LiquidRange(try rangeBound(lower), try rangeBound(upper)))
        default: return .string("")
        }
    }

    /// The value of `expression` after its filters.
    func evaluate(_ expression: FilteredExpression) throws -> LiquidValue {
        var value = try evaluate(expression.expression)
        for call in expression.filters {
            value = try apply(call, to: value)
        }
        return value
    }

    /// A range bound. A double written in the template is truncated, as Shopify does when it parses the range; one
    /// read from a variable is an error.
    private func rangeBound(_ expression: Expression) throws -> Int {
        if case .literal(.double(let literal)) = expression, let truncated = Int(exactly: literal.rounded(.towardZero))
        {
            return truncated
        }
        let value = try evaluate(expression)
        guard let bound = value.rangeBound else {
            throw failure(.argument, "invalid integer")
        }
        return bound
    }

    /// An integer argument of `for` or `tablerow`, read as Shopify's `Utils.to_integer` reads it.
    func integer(_ expression: Expression) throws -> Int {
        guard let value = try evaluate(expression).strictInteger else {
            throw failure(.argument, "invalid integer")
        }
        return value
    }

    // MARK: Filters

    @inline(never)
    private func apply(_ call: FilterCall, to input: LiquidValue) throws -> LiquidValue {
        let positional = try call.positional.map(evaluate)
        var keyword = LiquidObject()
        for argument in call.keyword {
            keyword[argument.name] = try evaluate(argument.value)
        }
        let result: LiquidValue
        do {
            result = try call.filter.function(
                input, FilterArguments(positional: positional, keyword: keyword), state.filterContext)
        } catch {
            throw located(error, at: call.sourceOffset)
        }
        try checkAssignCost(of: result, at: call.sourceOffset)
        return result
    }

    /// Throws when `value` is larger than ``LiquidLimits/maxAssignBytes`` allows.
    func checkAssignCost(of value: LiquidValue, at offset: Int? = nil) throws {
        guard value.assignCost <= state.limits.maxAssignBytes else {
            throw failure(
                .limitExceeded(.assignBytes),
                "A value of \(value.assignCost) bytes exceeds the limit of \(state.limits.maxAssignBytes)", at: offset)
        }
    }
}
