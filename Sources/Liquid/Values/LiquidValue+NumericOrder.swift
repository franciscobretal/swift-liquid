extension LiquidValue {
    /// Whether the value is an ``int(_:)`` or a ``double(_:)``.
    package var isNumber: Bool {
        switch self {
        case .int, .double: true
        default: false
        }
    }

    /// Orders two numbers exactly, as Ruby compares an Integer with a Float: `9007199254740993` is greater than
    /// `9007199254740992.0`, though converting it to a double would make them equal.
    ///
    /// - Returns: The order, or `nil` when either value is not a number or is NaN.
    package func numericOrder(comparedTo other: LiquidValue) -> Order? {
        switch (self, other) {
        case (.int(let left), .int(let right)): return Order(left, right)
        case (.double(let left), .double(let right)): return left.isNaN || right.isNaN ? nil : Order(left, right)
        case (.int(let left), .double(let right)): return Self.order(left, right)
        case (.double(let left), .int(let right)): return Self.order(right, left)?.reversed
        default: return nil
        }
    }

    /// Orders an integer and a double without rounding the integer.
    private static func order(_ integer: Int, _ number: Double) -> Order? {
        guard !number.isNaN else {
            return nil
        }
        guard let whole = Int(exactly: number.rounded(.down)) else {
            return number > 0 ? .ascending : .descending
        }
        guard integer == whole else {
            return Order(integer, whole)
        }
        return number > Double(whole) ? .ascending : .same
    }
}

extension LiquidValue.Order {
    /// The order with its sides swapped.
    var reversed: Self {
        switch self {
        case .ascending: .descending
        case .same: .same
        case .descending: .ascending
        }
    }
}
