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
        let (digits, exponent) = shortestDigits(number.magnitude)
        let sign = number.sign == .minus ? "-" : ""
        if exponent > 0 && exponent <= largestPlainExponent {
            return sign + plainAboveOne(digits, exponent)
        }
        if exponent <= 0 && exponent >= smallestPlainExponent {
            return sign + "0." + String(repeating: "0", count: -exponent) + digits
        }
        return sign + scientific(digits, exponent)
    }

    /// The shortest digits that round-trip `magnitude`, and the position of the decimal point: the value is
    /// `0.digits × 10^exponent`.
    static func shortestDigits(_ magnitude: Double) -> (digits: String, exponent: Int) {
        let description = magnitude.description
        let parts = description.split(separator: "e", maxSplits: 1)
        let mantissa = parts.first.map(String.init) ?? description
        let written = parts.count > 1 ? Int(parts[1]) ?? 0 : 0
        let pieces = mantissa.split(separator: ".", omittingEmptySubsequences: false)
        let whole = pieces.first.map(String.init) ?? ""
        let fraction = pieces.count > 1 ? String(pieces[1]) : ""
        var digits = Substring(whole + fraction)
        var exponent = whole.count + written
        while digits.first == "0" && digits.count > 1 {
            digits.removeFirst()
            exponent -= 1
        }
        while digits.last == "0" && digits.count > 1 {
            digits.removeLast()
        }
        return digits == "0" ? ("0", 1) : (String(digits), exponent)
    }

    private static func plainAboveOne(_ digits: String, _ exponent: Int) -> String {
        guard digits.count > exponent else {
            return digits + String(repeating: "0", count: exponent - digits.count) + ".0"
        }
        let point = digits.index(digits.startIndex, offsetBy: exponent)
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
