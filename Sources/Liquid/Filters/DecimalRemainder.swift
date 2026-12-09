/// Ruby's `BigDecimal#%` for numbers of any exponent: `1e300 % 7.5` is `2.5`, as in Shopify, where `Double`'s
/// remainder gives `0`.
///
/// Each number is read as `significand × 10^exponent`, its shortest digits. Both are scaled to whole numbers; the
/// divisor must then fit an `Int`, and the dividend, which may have hundreds of digits, is reduced modulo it by
/// modular exponentiation of its power of ten, in a number of steps logarithmic in the exponent.
enum DecimalRemainder {
    /// `left` modulo `right`, with the sign of `right`, or `nil` when either is not finite, `right` is zero, or
    /// the divisor does not fit an `Int` once scaled.
    static func of(_ left: FilterNumber, _ right: FilterNumber) -> DecimalNumber? {
        guard let dividend = Term(left), let divisor = Term(right), divisor.significand != 0 else {
            return nil
        }
        let scale = max(0, -dividend.exponent, -divisor.exponent)
        guard scale <= 18, let modulus = divisor.scaled(by: scale) else {
            return nil
        }
        let power = powerOfTen(dividend.exponent + scale, modulo: modulus)
        let magnitude = multiplied(dividend.significand % modulus, power, modulo: modulus)
        return DecimalNumber(
            significand: floored(magnitude, dividendIsNegative: dividend.isNegative, divisor: divisor, modulus),
            scale: scale)
    }

    /// The remainder of the magnitudes, given the sign of the divisor as Ruby's floored modulo does.
    private static func floored(_ magnitude: UInt, dividendIsNegative: Bool, divisor: Term, _ modulus: UInt) -> Int {
        var remainder = magnitude
        if remainder != 0 && dividendIsNegative != divisor.isNegative {
            remainder = modulus - remainder
        }
        let value = Int(remainder)
        return divisor.isNegative ? -value : value
    }

    private static func powerOfTen(_ exponent: Int, modulo modulus: UInt) -> UInt {
        var result: UInt = 1 % modulus
        var base: UInt = 10 % modulus
        var exponent = exponent
        while exponent > 0 {
            if exponent & 1 == 1 {
                result = multiplied(result, base, modulo: modulus)
            }
            base = multiplied(base, base, modulo: modulus)
            exponent >>= 1
        }
        return result
    }

    /// `left × right mod modulus`, for `left` and `right` below `modulus`, without overflow.
    private static func multiplied(_ left: UInt, _ right: UInt, modulo modulus: UInt) -> UInt {
        let product = left.multipliedFullWidth(by: right)
        return modulus.dividingFullWidth(product).remainder
    }

    /// A number as `significand × 10^exponent`, the significand's magnitude below `2^63`.
    private struct Term {
        let significand: UInt
        let exponent: Int
        let isNegative: Bool

        init?(_ number: FilterNumber) {
            switch number {
            case .integer(let integer):
                self.init(significand: integer.magnitude, exponent: 0, isNegative: integer < 0)
            case .float(let float):
                guard float.isFinite, case (let digits, let exponent) = RubyFloat.shortestDigits(float.magnitude),
                    let significand = UInt(digits)
                else {
                    return nil
                }
                self.init(
                    significand: significand, exponent: exponent - digits.utf8.count, isNegative: float.sign == .minus)
            }
        }

        private init(significand: UInt, exponent: Int, isNegative: Bool) {
            self.significand = significand
            self.exponent = exponent
            self.isNegative = isNegative
        }

        /// The significand times `10^(exponent + scale)`, when it fits an `Int`.
        func scaled(by scale: Int) -> UInt? {
            guard let power = DecimalNumber.powerOfTen(exponent + scale) else {
                return nil
            }
            let (value, overflow) = significand.multipliedReportingOverflow(by: UInt(power))
            return overflow || value > UInt(Int.max) ? nil : value
        }
    }
}
