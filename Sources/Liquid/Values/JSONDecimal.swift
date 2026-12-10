/// A JSON number's decimal digits, reduced to what decides the nearest `Double`.
///
/// The standard library's `Double(_:)` rounds decimal text correctly, but some toolchains reject text longer than
/// 16 KiB, and a document may hold a number of any length. The nearest `Double` depends on at most 768 significant
/// digits and on whether any digit after them is nonzero, and a decimal exponent beyond ±400 already decides between
/// zero and out of range, so the reduced text is short whatever the document holds. Trailing zeros are dropped too:
/// `Double(_:)` treats digits past its own 768 as nonzero, which would break a tie that zeros leave exact.
struct JSONDecimal {
    /// The significant digits kept: as many as can decide a rounding.
    private static let maxDigits = 768
    /// A decimal exponent beyond which the value is out of range or rounds to zero.
    private static let decidedExponent = 400
    /// A cap on the exponent read: far beyond the decided one and beyond any document's length, so an exponent that
    /// cancels the shift of a very long run of digits still lands where it should, and adding it cannot overflow.
    private static let exponentCap = Int.max / 4

    private var isNegative = false
    /// The significant digits, without leading zeros, as ASCII.
    private var digits: [UInt8] = []
    /// Whether a nonzero digit was dropped past ``maxDigits``.
    private var droppedNonzero = false
    /// The value is `0.digits × 10^point`.
    private var point = 0

    /// Reduces the number written in `text`, which the reader has checked against JSON's grammar.
    init(_ text: ArraySlice<UInt8>) {
        var index = text.startIndex
        isNegative = text.first == ASCII.dash
        index += isNegative ? 1 : 0
        index = readDigits(text, from: index, isFraction: false)
        if index < text.endIndex, text[index] == ASCII.dot {
            index = readDigits(text, from: index + 1, isFraction: true)
        }
        if index < text.endIndex {
            point += Self.exponent(text[(index + 1)...])
        }
    }

    /// The nearest `Double`: infinite when the number is too large for one, `nil` only if the standard library
    /// rejects the reduced text.
    var double: Double? {
        let zero: Double = isNegative ? -0.0 : 0.0
        guard !digits.isEmpty, point >= -Self.decidedExponent else {
            return zero
        }
        guard point <= Self.decidedExponent else {
            return isNegative ? -.infinity : .infinity
        }
        // A dropped nonzero digit stands as a final 1, after every kept digit, zeros included.
        let mantissa = droppedNonzero ? digits + [UInt8(ascii: "1")] : Array(digits[..<significantEnd])
        let text = (isNegative ? "-" : "") + "0." + String(decoding: mantissa, as: UTF8.self) + "e\(point)"
        return Double(text)
    }

    /// Where the digits end without their trailing zeros. The first digit is never zero.
    private var significantEnd: Int {
        var end = digits.count
        while end > 1, digits[end - 1] == ASCII.zero {
            end -= 1
        }
        return end
    }

    private mutating func readDigits(_ text: ArraySlice<UInt8>, from start: Int, isFraction: Bool) -> Int {
        var index = start
        while index < text.endIndex, ASCII.isDigit(text[index]) {
            take(text[index], isFraction: isFraction)
            index += 1
        }
        return index
    }

    private mutating func take(_ digit: UInt8, isFraction: Bool) {
        if digits.isEmpty && digit == ASCII.zero {
            point -= isFraction ? 1 : 0
            return
        }
        point += isFraction ? 0 : 1
        guard digits.count < Self.maxDigits else {
            droppedNonzero = droppedNonzero || digit != ASCII.zero
            return
        }
        digits.append(digit)
    }

    /// The exponent after `e`, capped at ``exponentCap`` in magnitude.
    private static func exponent(_ text: ArraySlice<UInt8>) -> Int {
        let isNegative = text.first == ASCII.dash
        var magnitude = 0
        for byte in text where ASCII.isDigit(byte) {
            guard magnitude <= exponentCap / 10 else {
                return isNegative ? -exponentCap : exponentCap
            }
            magnitude = min(magnitude * 10 + Int(byte - ASCII.zero), exponentCap)
        }
        return isNegative ? -magnitude : magnitude
    }
}
