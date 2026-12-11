/// An exact decimal, `significand × 10^-scale`, standing in for Ruby's `BigDecimal` so that `0.1 | plus: 0.2` is
/// `0.3` as in Shopify, not `0.30000000000000004`.
///
/// Every operation is checked: when a result does not fit, it returns `nil` and the caller falls back to `Double`
/// arithmetic.
struct DecimalNumber: Equatable {
    /// The digits, as an integer.
    let significand: Int
    /// How many of the digits are after the decimal point; never negative.
    let scale: Int

    /// The largest scale kept, so that aligning two numbers stays within an `Int`.
    private static let maxScale = 18

    init(significand: Int, scale: Int) {
        self.significand = significand
        self.scale = scale
    }

    /// An integer.
    init(_ integer: Int) {
        self.init(significand: integer, scale: 0)
    }

    /// The decimal Ruby reads a float as (`BigDecimal(float.to_s)`): its shortest round-tripping digits. `nil` for
    /// NaN, infinities and numbers whose digits do not fit.
    init?(_ number: Double) {
        guard number.isFinite else {
            return nil
        }
        let shortest = ShortestDigits(number.magnitude)
        let scale = shortest.count - shortest.exponent
        let signed = number.sign == .minus ? -shortest.value : shortest.value
        guard scale < 0 else {
            guard scale <= Self.maxScale else {
                return nil
            }
            self.init(significand: signed, scale: scale)
            return
        }
        guard let power = Self.powerOfTen(-scale) else {
            return nil
        }
        let (value, overflow) = signed.multipliedReportingOverflow(by: power)
        guard !overflow else {
            return nil
        }
        self.init(significand: value, scale: 0)
    }

    /// The nearest `Double`. A significand of at most 53 bits and a power of ten up to `10^22` are both doubles
    /// exactly, so dividing one by the other rounds once, to the nearest double, as reading the digits does; any
    /// other decimal is read from its digits.
    var double: Double {
        guard significand.magnitude <= 1 << 53, Self.exactPowersOfTen.indices.contains(scale) else {
            return DecimalDouble.nearest(
                significand: UInt64(significand.magnitude), exponent: -scale, isNegative: significand < 0)
        }
        return Double(significand) / Self.exactPowersOfTen[scale]
    }

    /// `10^0` through `10^22`, the powers of ten a `Double` holds exactly.
    private static let exactPowersOfTen: [Double] = [
        1e0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15, 1e16, 1e17, 1e18, 1e19,
        1e20, 1e21, 1e22,
    ]

    /// `10^0` through `10^18`, every power of ten an `Int` holds.
    private static let powersOfTen: [Int] = (0...18).reduce(into: []) { powers, _ in
        powers.append((powers.last ?? 1) * (powers.isEmpty ? 1 : 10))
    }

    /// `10^exponent`, or `nil` when it does not fit an `Int`.
    static func powerOfTen(_ exponent: Int) -> Int? {
        powersOfTen.indices.contains(exponent) ? powersOfTen[exponent] : nil
    }

    /// The significand at `scale`, which must be at least this number's scale, or `nil` when it does not fit.
    func significand(atScale target: Int) -> Int? {
        guard let power = Self.powerOfTen(target - scale),
            case (let value, false) = significand.multipliedReportingOverflow(by: power)
        else {
            return nil
        }
        return value
    }

    /// Both significands at the larger of the two scales.
    private static func aligned(_ left: DecimalNumber, _ right: DecimalNumber) -> (Int, Int, scale: Int)? {
        let scale = max(left.scale, right.scale)
        guard let first = left.significand(atScale: scale), let second = right.significand(atScale: scale) else {
            return nil
        }
        return (first, second, scale)
    }

    static func + (left: DecimalNumber, right: DecimalNumber) -> DecimalNumber? {
        guard let (first, second, scale) = aligned(left, right) else {
            return nil
        }
        let (sum, overflow) = first.addingReportingOverflow(second)
        return overflow ? nil : DecimalNumber(significand: sum, scale: scale)
    }

    static func - (left: DecimalNumber, right: DecimalNumber) -> DecimalNumber? {
        guard let (first, second, scale) = aligned(left, right) else {
            return nil
        }
        let (difference, overflow) = first.subtractingReportingOverflow(second)
        return overflow ? nil : DecimalNumber(significand: difference, scale: scale)
    }

    static func * (left: DecimalNumber, right: DecimalNumber) -> DecimalNumber? {
        let (product, overflow) = left.significand.multipliedReportingOverflow(by: right.significand)
        let scale = left.scale + right.scale
        guard !overflow, scale <= maxScale else {
            return nil
        }
        return DecimalNumber(significand: product, scale: scale)
    }

    /// The most significant digits a quotient keeps, as many as an `Int` always holds. `BigDecimal` keeps more;
    /// the quotient becomes a `Double` at once, which holds 17.
    private static let quotientDigits = 18

    /// `left / right` by long division, to ``quotientDigits`` significant digits, truncated; `nil` when `right` is
    /// zero or a step does not fit. `0.3 / 0.1` is exactly `3`. The quotient's scale may pass ``maxScale``: it is
    /// read as a `Double` at once, never aligned with another decimal.
    static func / (left: DecimalNumber, right: DecimalNumber) -> DecimalNumber? {
        guard let (first, second, _) = aligned(left, right), second != 0, first != .min, second != .min else {
            return nil
        }
        let negative = (first < 0) != (second < 0)
        guard let quotient = longDivision(first.magnitude, second.magnitude) else {
            return nil
        }
        return DecimalNumber(
            significand: negative ? -quotient.significand : quotient.significand, scale: quotient.scale)
    }

    private static func longDivision(_ dividend: UInt, _ divisor: UInt) -> DecimalNumber? {
        // Both are magnitudes of `Int`s, so the quotient fits one.
        var digits = Int(truncatingIfNeeded: dividend / divisor)
        var remainder = dividend % divisor
        var scale = 0
        // Ends within about 37 steps: the dividend is at least a 10^19th of the divisor, so 19 steps reach the first
        // significant digit, and 18 more fill them.
        while remainder != 0, digits < powersOfTen[quotientDigits - 1] {
            let (shifted, overflow) = remainder.multipliedReportingOverflow(by: 10)
            let (next, digitsOverflow) = digits.multipliedReportingOverflow(by: 10)
            guard !overflow, !digitsOverflow else {
                return nil
            }
            digits = next + Int(shifted / divisor)
            remainder = shifted % divisor
            scale += 1
        }
        return DecimalNumber(significand: digits, scale: scale)
    }

    /// Rounded to `places` decimal places, halves away from zero, as `BigDecimal#round`. `places` may be negative.
    func rounded(toPlaces places: Int) -> DecimalNumber? {
        guard places < scale else {
            return self
        }
        guard let divisor = Self.powerOfTen(scale - places) else {
            let roundsAway = scale - places == 19 && significand.magnitude >= 5_000_000_000_000_000_000
            return roundsAway ? nil : DecimalNumber(0)
        }
        let quotient = significand / divisor
        let remainder = significand % divisor
        let carry = remainder.magnitude >= (divisor.magnitude + 1) / 2 ? (significand < 0 ? -1 : 1) : 0
        let roundedValue = quotient + carry
        guard places < 0 else {
            return DecimalNumber(significand: roundedValue, scale: places)
        }
        guard let power = Self.powerOfTen(-places),
            case (let value, false) = roundedValue.multipliedReportingOverflow(by: power)
        else {
            return nil
        }
        return DecimalNumber(value)
    }
}
