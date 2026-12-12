extension Renderer {
    /// Arguments for a filter called with none, shared so that the call allocates nothing.
    private static let noArguments = FilterArguments()

    /// The value of `expression`. Its recursion is bounded by the expression's nesting, which the parser limits.
    mutating func evaluate(_ expression: Expression) throws -> LiquidValue {
        guard case .path(let path) = expression else {
            return try evaluateOther(expression)
        }
        return try evaluate(path)
    }

    @inline(never)
    private mutating func evaluateOther(_ expression: Expression) throws -> LiquidValue {
        switch expression {
        case .literal(let value): return value
        case .range(let lower, let upper): return .range(try range(lower, upper))
        case .path(let path): return try evaluate(path)
        case .empty, .blank: return .string("")
        }
    }

    /// The value of `expression` after its filters.
    mutating func evaluate(_ expression: FilteredExpression) throws -> LiquidValue {
        var value = try evaluate(expression.expression)
        for call in expression.filters {
            value = try apply(call, to: value)
        }
        return value
    }

    /// A range. Two literal bounds are read as Shopify reads them when it parses the range, with Ruby's `to_i`, which
    /// truncates a double; a range with a variable bound is read as it renders, where a double is an error.
    private mutating func range(_ lower: Expression, _ upper: Expression) throws -> LiquidRange {
        guard case .literal(let first) = lower, case .literal(let last) = upper else {
            return LiquidRange(try rangeBound(lower), try rangeBound(upper))
        }
        guard let firstBound = first.truncatedInteger, let lastBound = last.truncatedInteger else {
            throw failure(.argument, "invalid integer")
        }
        return LiquidRange(firstBound, lastBound)
    }

    private mutating func rangeBound(_ expression: Expression) throws -> Int {
        guard let bound = try evaluate(expression).rangeBound else {
            throw failure(.argument, "invalid integer")
        }
        return bound
    }

    /// An integer argument of `for`, read as Shopify's `Utils.to_integer` reads it.
    mutating func strictInteger(_ value: LiquidValue) throws -> Int {
        guard let integer = value.strictInteger else {
            throw failure(.argument, "invalid integer")
        }
        return integer
    }

    /// An integer argument of `tablerow`, read with Ruby's `to_i`.
    mutating func truncatedInteger(_ value: LiquidValue) throws -> Int {
        guard let integer = value.truncatedInteger else {
            throw failure(.argument, "invalid integer")
        }
        return integer
    }

    // MARK: Filters

    /// Calls a filter, counting a point for the call, the cost of what it returns, which is checked against
    /// ``LiquidLimits/maxAssignBytes``, and, for a standard filter, the cost of what it read, at the rate for text.
    @inline(never)
    private mutating func apply(_ call: FilterCall, to input: LiquidValue) throws -> LiquidValue {
        try countNode()
        let arguments = call.positional.isEmpty && call.keyword.isEmpty ? Self.noArguments : try arguments(of: call)
        let result: LiquidValue
        var work = 0
        do {
            result = try run(call.filter, input, arguments, work: &work)
        } catch {
            try charge(LiquidValue.textCost(work))
            try checkDeadline()
            throw located(error, at: call.sourceOffset)
        }
        try charge(LiquidValue.textCost(work))
        try checkAssignCost(of: result, at: call.sourceOffset)
        try charge(LiquidValue.textCost(result.assignCost))
        return result
    }

    private mutating func run(
        _ filter: Filter, _ input: LiquidValue, _ arguments: FilterArguments, work: inout Int
    ) throws -> LiquidValue {
        guard let metered = filter.metered else {
            return try filter.function(input, arguments, state.filterContext)
        }
        guard !filter.readsProperties || !hasSelfObject else {
            return try runReadingSelf(metered, input, arguments, work: &work)
        }
        var context = state.filterContext
        context.allowance = ScoreAllowance(remainingScore: state.remainingScore, deadline: state.deadline)
        return try metered(input, arguments, context, &work)
    }

    /// Runs a standard filter that reads properties in a render that has a `self` object. When the call reads a
    /// property and its input may hold a `self` object, the scopes `self` objects read are bound for the call, so
    /// that a property of one reads a variable; binding them costs more than most calls, so no other call does.
    @inline(never)
    private mutating func runReadingSelf(
        _ metered: Filter.MeteredFunction, _ input: LiquidValue, _ arguments: FilterArguments, work: inout Int
    ) throws -> LiquidValue {
        var context = state.filterContext
        context.allowance = ScoreAllowance(remainingScore: state.remainingScore, deadline: state.deadline)
        let readsAProperty = !arguments.positional.isEmpty || !arguments.keyword.isEmpty
        guard readsAProperty, Self.mayHoldDrops(input) else {
            return try metered(input, arguments, context, &work)
        }
        return try SelfScopes.$current.withValue(selfScopes()) {
            try metered(input, arguments, context, &work)
        }
    }

    /// Whether a filter that reads a property of each value of `input` may meet a drop, and so a `self` object: the
    /// input is one, or an array that holds one or holds an array, which the filter flattens. Only the top level is
    /// looked at, so the check costs a step per element the filter reads anyway.
    private static func mayHoldDrops(_ input: LiquidValue) -> Bool {
        switch input {
        case .drop: true
        case .array(let elements): elements.contains(where: isDropOrArray)
        default: false
        }
    }

    private static func isDropOrArray(_ value: LiquidValue) -> Bool {
        switch value {
        case .drop, .array: true
        default: false
        }
    }

    private mutating func arguments(of call: FilterCall) throws -> FilterArguments {
        // Each argument is evaluated, so each scores a point, however many a filter accepts.
        try charge(call.positional.count + call.keyword.count)
        let positional = try call.positional.map { try evaluate($0) }
        var keyword = LiquidObject()
        for argument in call.keyword {
            keyword[argument.name] = try evaluate(argument.value)
        }
        return FilterArguments(positional: positional, keyword: keyword)
    }

    /// Throws when `value` alone is larger than ``LiquidLimits/maxAssignBytes`` allows.
    mutating func checkAssignCost(of value: LiquidValue, at offset: Int? = nil) throws {
        guard value.assignCost <= state.limits.maxAssignBytes else {
            throw failure(
                .limitExceeded(.assignBytes),
                "A value of \(value.assignCost) bytes exceeds the limit of \(state.limits.maxAssignBytes)", at: offset)
        }
    }

    // MARK: Text

    /// The value as Ruby's `to_s` writes it, as a key: scalars as they are output, arrays and objects as Ruby
    /// inspects them, counting each element and bounded by ``LiquidLimits/maxAssignBytes``.
    mutating func rubyString(_ value: LiquidValue) throws -> String {
        if let piece = value.outputPiece {
            return piece.text
        }
        var text = OutputBuffer.assignment(limit: state.limits.maxAssignBytes)
        do {
            try RubyInspection.write(value, visit: { try countNode() }) { piece in
                guard text.append(piece) else {
                    throw failure(
                        .limitExceeded(.assignBytes),
                        "A value of more than \(state.limits.maxAssignBytes) bytes was read as text")
                }
            }
        } catch let failure as ValueTraversalFailure {
            throw self.failure(.render, failure.message)
        }
        try charge(LiquidValue.inspectionCost(text.text.utf8.count))
        return text.text
    }
}
