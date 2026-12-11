/// The arithmetic filters. Inputs and arguments are read as Shopify reads them (see ``FilterNumber``): integer
/// arithmetic is checked, and floats are computed as exact decimals where they fit, so `0.1 | plus: 0.2` is `0.3`.
enum MathFilters {
    static let all: [Filter] = [
        abs, plus, minus, times, dividedBy, modulo, round, ceil, floor, atLeast, atMost,
    ]

    static let abs = FilterBuilder.make("abs") { input, run in
        switch try FilterNumber(input, run.budget) {
        case .integer(let number):
            guard let magnitude = Int(exactly: number.magnitude) else {
                throw FilterError.integerOverflow
            }
            return .int(magnitude)
        case .float(let number):
            return .double(number.magnitude)
        }
    }

    static let plus = binary("plus") { try $0.adding($1) }
    static let minus = binary("minus") { try $0.subtracting($1) }
    static let times = binary("times") { try $0.multiplying(by: $1) }
    static let dividedBy = binary("divided_by") { try $0.divided(by: $1) }
    static let modulo = binary("modulo") { try $0.modulo($1) }

    static let round = FilterBuilder.make("round", optional: 1) { input, run in
        let places = try FilterNumber(run.argument(0) ?? .int(0), run.budget).truncatedPlaces
        let number = try FilterNumber(input, run.budget)
        try chargeFloat(number, run)
        switch number {
        case .integer(let number): return .int(try Rounding.integer(number, toPlaces: places))
        case .float(let number) where places < 1: return .int(try Rounding.wholeNumber(number, toPlaces: places))
        case .float(let number): return .double(Rounding.float(number, toPlaces: places))
        }
    }

    static let ceil = FilterBuilder.make("ceil") { input, run in
        .int(try Rounding.toInteger(FilterNumber(input, run.budget), rule: .up))
    }

    static let floor = FilterBuilder.make("floor") { input, run in
        .int(try Rounding.toInteger(FilterNumber(input, run.budget), rule: .down))
    }

    static let atLeast = FilterBuilder.make("at_least", required: 1) { input, run in
        try bounded(input, run, keepBoundWhen: .descending)
    }

    static let atMost = FilterBuilder.make("at_most", required: 1) { input, run in
        try bounded(input, run, keepBoundWhen: .ascending)
    }

    private static func binary(
        _ name: String, _ operation: @escaping @Sendable (FilterNumber, FilterNumber) throws -> FilterNumber
    ) -> Filter {
        FilterBuilder.make(name, required: 1) { input, run in
            let left = try FilterNumber(input, run.budget)
            let right = try FilterNumber(run.argument(0) ?? .null, run.budget)
            try chargeFloat(left, run)
            try chargeFloat(right, run)
            return try operation(left, right).value
        }
    }

    /// The points an operation on a float scores, for each float operand: it is computed as an exact decimal, which
    /// takes about as long as ten nodes. Reading a long decimal from a string scores apart (see ``FilterNumber``).
    static let pointsPerFloat = 10

    /// Scores the work of computing with `number` when it is a float.
    private static func chargeFloat(_ number: FilterNumber, _ run: FilterRun) throws {
        guard case .float = number else {
            return
        }
        try run.budget.step(reading: pointsPerFloat * LiquidValue.textBytesPerPoint)
    }

    /// The input, or the argument when it compares to the input as `order`.
    private static func bounded(_ input: LiquidValue, _ run: FilterRun, keepBoundWhen order: LiquidValue.Order) throws
        -> LiquidValue
    {
        let bound = try FilterNumber(run.argument(0) ?? .null, run.budget).value
        let value = try FilterNumber(input, run.budget).value
        return bound.numericOrder(comparedTo: value) == order ? bound : value
    }
}
