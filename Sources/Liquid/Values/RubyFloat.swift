/// A double as Ruby prints it, which is how Shopify Liquid writes floats.
enum RubyFloat {
    /// The points writing a float as text scores, beyond the point of the value: finding its shortest digits takes
    /// about as long as several nodes. Wherever a float is written, inspected or read as text, it scores these.
    static let writingPoints = 6

    /// The largest exponent, writing the value as `0.digits × 10^exponent`, that Ruby prints without an exponent.
    private static let largestPlainExponent = 15
    /// The smallest such exponent Ruby prints without an exponent.
    private static let smallestPlainExponent = -3

    /// A float as Ruby's `Float#to_s` prints it: `1.0`, `0.0001`, `1.0e-05`, `1.0e+15`, `NaN`, `Infinity`.
    ///
    /// Ruby writes the shortest digits that read back as the same double, as Swift does, without an exponent from
    /// 0.0001 up to, but not including, 10^15, and with one outside that range; Swift switches at other points.
    static func text(_ number: Double) -> String {
        guard number.isFinite else {
            return number.isNaN ? "NaN" : (number < 0 ? "-Infinity" : "Infinity")
        }
        let shortest = ShortestDigits(number.magnitude)
        let (digits, exponent) = (shortest.text, shortest.exponent)
        let sign = number.sign == .minus ? "-" : ""
        if exponent > 0 && exponent <= largestPlainExponent {
            return sign + plainAboveOne(digits, exponent)
        }
        if exponent <= 0 && exponent >= smallestPlainExponent {
            return sign + "0." + String(repeating: "0", count: -exponent) + digits
        }
        return sign + scientific(digits, exponent)
    }

    /// `digits`, which are ASCII, with the decimal point after the first `exponent` of them.
    private static func plainAboveOne(_ digits: String, _ exponent: Int) -> String {
        let count = digits.utf8.count
        guard count > exponent else {
            return digits + String(repeating: "0", count: exponent - count) + ".0"
        }
        let point = digits.utf8.index(digits.utf8.startIndex, offsetBy: exponent)
        return digits[..<point] + "." + digits[point...]
    }

    private static func scientific(_ digits: String, _ exponent: Int) -> String {
        let rest = digits.dropFirst()
        let power = exponent - 1
        let powerDigits = String(power.magnitude)
        let paddedPower = powerDigits.count < 2 ? "0" + powerDigits : powerDigits
        return "\(digits.prefix(1)).\(rest.isEmpty ? "0" : rest)e\(power < 0 ? "-" : "+")\(paddedPower)"
    }
}
