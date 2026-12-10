extension FilterNumber {
    /// `self + other`: checked for integers, exact decimals for floats.
    func adding(_ other: FilterNumber) throws -> FilterNumber {
        try combine(other, integer: { $0.addingReportingOverflow($1) }, decimal: { $0 + $1 }, double: { $0 + $1 })
    }

    /// `self - other`.
    func subtracting(_ other: FilterNumber) throws -> FilterNumber {
        try combine(
            other, integer: { $0.subtractingReportingOverflow($1) }, decimal: { $0 - $1 }, double: { $0 - $1 })
    }

    /// `self × other`.
    func multiplying(by other: FilterNumber) throws -> FilterNumber {
        try combine(
            other, integer: { $0.multipliedReportingOverflow(by: $1) }, decimal: { $0 * $1 }, double: { $0 * $1 })
    }

    /// `self / other`, rounded down for two integers as Ruby divides them. A float divided by zero, or anything
    /// divided by a float zero, is an infinity, or NaN for zero by zero, as Ruby's `BigDecimal` division gives.
    ///
    /// - Throws: ``FilterError/divisionByZero`` when both are integers and `other` is zero,
    ///   ``FilterError/integerOverflow`` for `Int.min / -1`.
    func divided(by other: FilterNumber) throws -> FilterNumber {
        guard other.double != 0 else {
            guard case .integer = self, case .integer = other else {
                return .float(double / other.double)
            }
            throw FilterError.divisionByZero
        }
        guard case .integer(let left) = self, case .integer(let right) = other else {
            if let left = decimal, let right = other.decimal, let quotient = left / right {
                return .float(quotient.double)
            }
            return .float(double / other.double)
        }
        guard let quotient = IntegerMath.flooredDivision(left, right) else {
            throw FilterError.integerOverflow
        }
        return .integer(quotient)
    }

    /// `self` modulo `other`, with the sign of `other` as in Ruby.
    ///
    /// - Throws: ``FilterError/divisionByZero`` when `other` is zero.
    func modulo(_ other: FilterNumber) throws -> FilterNumber {
        guard other.double != 0 else {
            throw FilterError.divisionByZero
        }
        if case .integer(let left) = self, case .integer(let right) = other {
            return .integer(IntegerMath.flooredModulo(left, right) ?? 0)
        }
        if let remainder = DecimalRemainder.of(self, other) {
            return .float(remainder.double)
        }
        return .float(Self.flooredModulo(double, other.double))
    }

    private static func flooredModulo(_ left: Double, _ right: Double) -> Double {
        let remainder = left.truncatingRemainder(dividingBy: right)
        return remainder != 0 && (remainder < 0) != (right < 0) ? remainder + right : remainder
    }

    private func combine(
        _ other: FilterNumber,
        integer: (Int, Int) -> (partialValue: Int, overflow: Bool),
        decimal: (DecimalNumber, DecimalNumber) -> DecimalNumber?,
        double: (Double, Double) -> Double
    ) throws -> FilterNumber {
        if case .integer(let left) = self, case .integer(let right) = other {
            let (result, overflow) = integer(left, right)
            guard !overflow else {
                throw FilterError.integerOverflow
            }
            return .integer(result)
        }
        if let left = self.decimal, let right = other.decimal, let result = decimal(left, right) {
            return .float(result.double)
        }
        return .float(double(self.double, other.double))
    }
}
