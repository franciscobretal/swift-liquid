/// The shortest decimal digits that read back as a double, as a number: the double's magnitude is
/// `0.digits × 10^exponent`, and `value` is the digits as an integer with no zero at either end.
///
/// The digits come from the standard library's description of the double, read byte by byte: it writes at most 17
/// significant digits, which an `Int` holds, so no text is split or copied to tell the digits from the exponent.
struct ShortestDigits {
    /// The digits as an integer: `125` for 0.125 and for 12,500. Zero only for zero.
    let value: Int
    /// How many digits ``value`` has.
    let count: Int
    /// Where the decimal point is: the magnitude is `0.digits × 10^exponent`.
    let exponent: Int

    /// The digits of a finite `magnitude`, which is not negative. Zero is the digit `0` with an exponent of 1.
    init(_ magnitude: Double) {
        self.init(reading: magnitude.description)
    }

    /// The digits of a number written as the standard library describes a double: `1234.5`, `0.001`, `1.5e-07`.
    /// Digits past those an `Int` holds are left out, and the exponent still says where the point is.
    init(reading description: String) {
        var reader = Reader()
        for byte in description.utf8 {
            reader.read(byte)
        }
        guard reader.value != 0 else {
            (value, count, exponent) = (0, 1, 1)
            return
        }
        var (value, count) = (reader.value, reader.digits - reader.leadingZeros)
        while value % 10 == 0 {
            value /= 10
            count -= 1
        }
        self.value = value
        self.count = count
        exponent = reader.wholeDigits + reader.writtenExponent - reader.leadingZeros
    }

    /// The digits as text.
    var text: String {
        String(value)
    }

    /// Reads a description such as `1234.5`, `0.001` or `1.5e-07` a byte at a time.
    private struct Reader {
        var value = 0
        /// The digits of the mantissa read into ``value``, and the zeros before its first other digit.
        var digits = 0
        var leadingZeros = 0
        /// The digits before the decimal point.
        var wholeDigits = 0
        private var exponentMagnitude = 0
        private var exponentIsNegative = false
        private var seenPoint = false
        /// Whether a digit did not fit ``value``: none after it is read, so the digits kept are the leading ones.
        private var isFull = false
        private var inExponent = false

        var writtenExponent: Int {
            exponentIsNegative ? -exponentMagnitude : exponentMagnitude
        }

        mutating func read(_ byte: UInt8) {
            switch byte {
            case UInt8(ascii: "0")...UInt8(ascii: "9"): readDigit(Int(byte - ASCII.zero))
            case ASCII.dot: seenPoint = true
            case UInt8(ascii: "e"), UInt8(ascii: "E"): inExponent = true
            case ASCII.dash: exponentIsNegative = inExponent
            default: break
            }
        }

        private mutating func readDigit(_ digit: Int) {
            guard !inExponent else {
                // A double's exponent has at most three digits; more than an `Int` holds are not read.
                exponentMagnitude = Self.appending(digit, to: exponentMagnitude) ?? exponentMagnitude
                return
            }
            if !seenPoint {
                wholeDigits += 1
            }
            guard !isFull else {
                return
            }
            guard value != 0 || digit != 0 else {
                digits += 1
                leadingZeros += 1
                return
            }
            // A double's description never has more digits than an `Int` holds. Were one to, the digits that fit are
            // kept and the rest left out, the exponent unchanged: the number rounded down, not other digits.
            guard let longer = Self.appending(digit, to: value) else {
                isFull = true
                return
            }
            value = longer
            digits += 1
        }

        private static func appending(_ digit: Int, to value: Int) -> Int? {
            let (shifted, overflow) = value.multipliedReportingOverflow(by: 10)
            let (sum, sumOverflow) = shifted.addingReportingOverflow(digit)
            return overflow || sumOverflow ? nil : sum
        }
    }
}
