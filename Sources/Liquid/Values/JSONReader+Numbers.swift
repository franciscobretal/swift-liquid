extension JSONReader {
    /// Powers of ten a `Double` holds exactly.
    private static let exactPowersOfTen: [Double] = [
        1e0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15, 1e16, 1e17, 1e18, 1e19,
        1e20, 1e21, 1e22,
    ]
    private static let maxExactSignificand: UInt64 = 1 << 53

    /// Reads a number: an ``LiquidValue/int(_:)`` when it is written without a fraction or exponent and fits an
    /// `Int`, a ``LiquidValue/double(_:)`` otherwise, as Ruby's `JSON.parse` returns an Integer or a Float.
    mutating func readNumber() throws(LiquidJSONError) -> LiquidValue {
        let start = position
        if peek() == ASCII.dash {
            position += 1
        }
        try skipIntegerPart()
        let isInteger = peek() != ASCII.dot && peek() != UInt8(ascii: "e") && peek() != UInt8(ascii: "E")
        if isInteger, let value = integer(in: start..<position) {
            return .int(value)
        }
        try skipFraction()
        try skipExponent()
        return .double(try double(in: start..<position))
    }

    private mutating func skipIntegerPart() throws(LiquidJSONError) {
        guard peek() != ASCII.zero else {
            position += 1
            if let byte = peek(), ASCII.isDigit(byte) {
                throw error(.syntax, "Numbers cannot have leading zeros", at: position - 1)
            }
            return
        }
        try skipDigits("Expected a digit")
    }

    private mutating func skipFraction() throws(LiquidJSONError) {
        guard peek() == ASCII.dot else {
            return
        }
        position += 1
        try skipDigits("Expected a digit after '.'")
    }

    private mutating func skipExponent() throws(LiquidJSONError) {
        guard peek() == UInt8(ascii: "e") || peek() == UInt8(ascii: "E") else {
            return
        }
        position += 1
        if peek() == ASCII.plus || peek() == ASCII.dash {
            position += 1
        }
        try skipDigits("Expected a digit in the exponent")
    }

    private mutating func skipDigits(_ expectation: String) throws(LiquidJSONError) {
        guard let byte = peek(), ASCII.isDigit(byte) else {
            throw unexpected(expectation)
        }
        while let byte = peek(), ASCII.isDigit(byte) {
            position += 1
        }
    }

    /// The integer written in `range`, or `nil` when it does not fit an `Int`. Digits are accumulated as a negative
    /// number, so `Int.min` fits.
    private func integer(in range: Range<Int>) -> Int? {
        let isNegative = bytes[range.lowerBound] == ASCII.dash
        var value = 0
        for byte in bytes[(isNegative ? range.lowerBound + 1 : range.lowerBound)..<range.upperBound] {
            let shifted = value.multipliedReportingOverflow(by: 10)
            let next = shifted.partialValue.subtractingReportingOverflow(Int(byte - ASCII.zero))
            guard !shifted.overflow, !next.overflow else {
                return nil
            }
            value = next.partialValue
        }
        guard isNegative else {
            let positive = 0.subtractingReportingOverflow(value)
            return positive.overflow ? nil : positive.partialValue
        }
        return value
    }

    private func double(in range: Range<Int>) throws(LiquidJSONError) -> Double {
        guard let parsed = exactDouble(in: range) ?? JSONDecimal(bytes[range]).double else {
            throw error(.syntax, "Number could not be read", at: range.lowerBound)
        }
        guard parsed.isFinite else {
            throw error(.numberOutOfRange, "Number is too large for a Double", at: range.lowerBound)
        }
        return parsed
    }

    /// The number in `range` when its significand and power of ten are both exact `Double`s, so one multiplication
    /// or division rounds it correctly; `nil` sends it to ``JSONDecimal``.
    private func exactDouble(in range: Range<Int>) -> Double? {
        let isNegative = bytes[range.lowerBound] == ASCII.dash
        let digitsStart = isNegative ? range.lowerBound + 1 : range.lowerBound
        guard let (significand, scale, end) = decimalSignificand(from: digitsStart, to: range.upperBound),
            significand <= Self.maxExactSignificand,
            let exponent = smallExponent(from: end, to: range.upperBound)
        else {
            return nil
        }
        let power = exponent + scale
        guard power >= -22, power <= 22 else {
            return nil
        }
        let magnitude =
            power < 0
            ? Double(significand) / Self.exactPowersOfTen[-power] : Double(significand) * Self.exactPowersOfTen[power]
        return isNegative ? -magnitude : magnitude
    }

    /// The digits from `start`, skipping the decimal point, as an integer of at most 19 significant digits; the power
    /// of ten the fraction digits scale it by; and where the digits end.
    private func decimalSignificand(from start: Int, to end: Int) -> (UInt64, Int, Int)? {
        var significand: UInt64 = 0
        var significantDigits = 0
        var scale = 0
        var inFraction = false
        var index = start
        while index < end, bytes[index] == ASCII.dot || ASCII.isDigit(bytes[index]) {
            let byte = bytes[index]
            index += 1
            if byte == ASCII.dot {
                inFraction = true
            } else if significantDigits < 19 {
                significantDigits += significand == 0 && byte == ASCII.zero ? 0 : 1
                scale -= inFraction ? 1 : 0
                // At most nineteen decimal digits, below `UInt64.max`: this cannot overflow.
                significand = significand * 10 + UInt64(byte - ASCII.zero)
            } else {
                return nil
            }
        }
        return (significand, scale, index)
    }

    /// The exponent written from `start`, which is `end` or an `e`, when it has at most four digits.
    private func smallExponent(from start: Int, to end: Int) -> Int? {
        guard start < end else {
            return 0
        }
        let sign = bytes[start + 1]
        let digitsStart = sign == ASCII.plus || sign == ASCII.dash ? start + 2 : start + 1
        guard end - digitsStart <= 4 else {
            return nil
        }
        // Four digits at most: no overflow.
        let magnitude = bytes[digitsStart..<end].reduce(0) { $0 * 10 + Int($1 - ASCII.zero) }
        return sign == ASCII.dash ? -magnitude : magnitude
    }
}
