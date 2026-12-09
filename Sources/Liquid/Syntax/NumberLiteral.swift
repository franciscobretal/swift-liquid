/// Reads numbers written in templates.
enum NumberLiteral {
    /// The most integer digits a finite `Double` can have: `Double.greatestFiniteMagnitude` is about 1.8e308.
    private static let maxFiniteIntegerDigits = 309
    /// More fraction digits than ever decide how a decimal rounds to a `Double` (at most 767 do); the rest only count
    /// as nonzero or not.
    private static let maxSignificantFractionDigits = 800

    /// `-?digits` as an integer, or as a double when it does not fit an `Int`; `-?digits.digits` as a double. `nil`
    /// when the text is not a number or its value is too large for a finite `Double`, however many digits it has.
    static func parse(_ bytes: ArraySlice<UInt8>) -> LiquidValue? {
        if !bytes.contains(ASCII.dot), let integer = integer(bytes) {
            return .int(integer)
        }
        guard let double = double(bytes), double.isFinite else {
            return nil
        }
        return .double(double)
    }

    /// The double `bytes` spell, read from a copy with leading zeros dropped and the fraction cut to the digits that
    /// matter, so the result never depends on how long the text is.
    private static func double(_ bytes: ArraySlice<UInt8>) -> Double? {
        let negative = bytes.first == ASCII.dash
        let unsigned = negative ? bytes.dropFirst() : bytes
        let dot = unsigned.firstIndex(of: ASCII.dot)
        let integerDigits = unsigned[..<(dot ?? unsigned.endIndex)].drop { $0 == ASCII.zero }
        guard integerDigits.count <= maxFiniteIntegerDigits else {
            return .infinity
        }
        let fraction = dot.map { unsigned[($0 + 1)...] } ?? []
        let kept = fraction.prefix(maxSignificantFractionDigits)
        let sticky = fraction.dropFirst(maxSignificantFractionDigits).contains { $0 != ASCII.zero }
        let integerText = integerDigits.isEmpty ? "0" : String(decoding: integerDigits, as: UTF8.self)
        let fractionText = dot == nil ? "" : "." + String(decoding: kept, as: UTF8.self) + (sticky ? "1" : "")
        return Double((negative ? "-" : "") + integerText + fractionText)
    }

    /// The integer written as `-?digits`, or `nil` when it overflows or is not one.
    static func integer(_ bytes: ArraySlice<UInt8>) -> Int? {
        let negative = bytes.first == ASCII.dash
        let digits = negative ? bytes.dropFirst() : bytes
        guard !digits.isEmpty else {
            return nil
        }
        var value = 0
        for byte in digits {
            guard ASCII.isDigit(byte) else {
                return nil
            }
            let (shifted, overflow) = value.multipliedReportingOverflow(by: 10)
            let digit = Int(byte - ASCII.zero)
            let (sum, carry) =
                negative ? shifted.subtractingReportingOverflow(digit) : shifted.addingReportingOverflow(digit)
            guard !overflow, !carry else {
                return nil
            }
            value = sum
        }
        return value
    }
}
