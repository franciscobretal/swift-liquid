/// Reads decimal digits as the nearest `Double`. Every conversion from text to a `Double` in the library goes
/// through here, and none through the standard library or the C library.
///
/// Both trap on some decimal text: Swift 6.4's `Double(_: String)` and the `strtod` of recent Apple systems share an
/// arbitrary-precision division that fails an assertion for certain numbers of 58 or more digits, and text from a
/// template or its data must never end the process.
///
/// The conversion here is exact arithmetic on whole numbers. `digits × 10^exponent` is a ratio of two integers; the
/// first 64 bits of that ratio are computed with whether any bit after them is set; and those round to the 53 bits
/// of a `Double`, or the fewer of a subnormal, to the nearest, a tie going to the even one, as IEEE 754 reads a
/// decimal. Up to 19 digits and a power of ten up to `10^27` take one multiplication or division of machine words;
/// anything else takes the division of two ``BigNatural``s. Those are bounded: the nearest `Double` depends on at
/// most 768 significant digits and on whether any digit after them is nonzero, and a decimal exponent beyond ±400
/// already decides between zero and infinity.
enum DecimalDouble {
    /// The significant digits kept: as many as can decide a rounding.
    private static let maxDigits = 768
    /// A decimal exponent beyond which a number of one significant digit or more is infinite, or rounds to zero.
    private static let decidedExponent = 400
    /// A cap on the exponent and on the digit count added to it, so that the sum cannot overflow.
    private static let exponentCap = Int.max / 4
    /// The most digits whose value always fits a `UInt64`, which holds any number below `10^19`.
    private static let maxWordDigits = 19
    /// `5^0` through `5^27`, every power of five a `UInt64` holds.
    private static let powersOfFive: [UInt64] = (0...27).reduce(into: []) { powers, _ in
        powers.append((powers.last ?? 1) &* (powers.isEmpty ? 1 : 5))
    }
    /// The binary point of the least number whose first 64 bits reach a subnormal's last place, `2^-1074`.
    private static let subnormalPoint = -1010

    /// The `Double` nearest `significand × 10^exponent`, negated when `isNegative`: infinite when the number is too
    /// large for a finite one, zero or subnormal when it is too small for a normal one.
    static func nearest(significand: UInt64, exponent: Int, isNegative: Bool = false) -> Double {
        let magnitude = magnitude(significand, exponent)
        return isNegative ? -magnitude : magnitude
    }

    /// The `Double` nearest `digits × 10^exponent`, negated when `isNegative`. `digits` are ASCII, of any number,
    /// with any leading zeros; `nil` when there are none or one of them is not a digit.
    static func nearest(digits: some Collection<UInt8>, exponent: Int, isNegative: Bool = false) -> Double? {
        guard !digits.isEmpty, digits.allSatisfy(ASCII.isDigit) else {
            return nil
        }
        let significant = digits.drop { $0 == ASCII.zero }
        let capped = min(max(exponent, -exponentCap), exponentCap)
        let magnitude =
            significant.count <= maxWordDigits
            ? magnitude(word(significant), capped) : magnitude(long: significant, capped)
        return isNegative ? -magnitude : magnitude
    }

    /// The `Double` nearest the number written as `-?digits` or `-?digits.digits`; `nil` for any other text.
    static func nearest(decimal bytes: ArraySlice<UInt8>) -> Double? {
        let isNegative = bytes.first == ASCII.dash
        let unsigned = isNegative ? bytes.dropFirst() : bytes
        let dot = unsigned.firstIndex(of: ASCII.dot) ?? unsigned.endIndex
        let whole = unsigned[..<dot]
        let fraction = unsigned[dot...].dropFirst()
        guard !whole.isEmpty, dot == unsigned.endIndex || !fraction.isEmpty else {
            return nil
        }
        // Digits few enough to fit a word are read where they are, around the dot; more are copied.
        guard unsigned.count > maxWordDigits + 1 else {
            let short = unsigned.lazy.filter { $0 != ASCII.dot }
            return fraction.contains(ASCII.dot)
                ? nil : nearest(digits: short, exponent: -fraction.count, isNegative: isNegative)
        }
        var digits: [UInt8] = []
        digits.reserveCapacity(unsigned.count)
        digits.append(contentsOf: whole)
        digits.append(contentsOf: fraction)
        return nearest(digits: digits, exponent: -fraction.count, isNegative: isNegative)
    }

    /// The number that at most 19 digits write.
    private static func word(_ digits: some Collection<UInt8>) -> UInt64 {
        digits.reduce(0) { $0 &* 10 &+ UInt64($1 &- ASCII.zero) }
    }

    private static func magnitude(_ significand: UInt64, _ exponent: Int) -> Double {
        // A `UInt64` is below 10^20.
        guard significand != 0, exponent >= -decidedExponent - maxWordDigits - 1 else {
            return 0
        }
        guard exponent <= decidedExponent else {
            return .infinity
        }
        if powersOfFive.indices.contains(exponent) {
            return product(significand, powerOfTen: exponent)
        }
        if powersOfFive.indices.contains(-exponent) {
            return quotient(significand, powerOfTen: -exponent)
        }
        var numerator = BigNatural(significand)
        return ratio(&numerator, exponent)
    }

    /// The number written by more digits than fit a word, none of them a leading zero, times `10^exponent`.
    private static func magnitude(long significant: some Collection<UInt8>, _ exponent: Int) -> Double {
        // The value is `0.digits × 10^point`.
        let point = exponent + min(significant.count, exponentCap)
        guard point >= -decidedExponent else {
            return 0
        }
        guard point <= decidedExponent else {
            return .infinity
        }
        var digits = Array(significant.prefix(maxDigits))
        if significant.dropFirst(maxDigits).contains(where: { $0 != ASCII.zero }) {
            // A dropped nonzero digit stands as a final 1, after every kept digit.
            digits.append(UInt8(ascii: "1"))
        }
        // Zeros at the end only move the point, and what is left may fit a word. The first digit is not a zero.
        while digits.last == ASCII.zero {
            digits.removeLast()
        }
        guard digits.count > maxWordDigits else {
            return magnitude(word(digits), point - digits.count)
        }
        var numerator = BigNatural(decimalDigits: digits)
        return ratio(&numerator, point - digits.count)
    }

    /// `significand × 10^power` for a power up to 27: the product with `5^power` fits 128 bits exactly.
    private static func product(_ significand: UInt64, powerOfTen power: Int) -> Double {
        let wide = significand.multipliedFullWidth(by: powersOfFive[power])
        let (high, low) = wide.high == 0 ? (wide.low, 0) : wide
        let width = wide.high == 0 ? UInt64.bitWidth : 2 * UInt64.bitWidth
        // Shifting by all 64 bits gives zero, so a product with no leading zero takes nothing from its low half.
        let zeros = high.leadingZeroBitCount
        let bits = high << UInt64(zeros) | low >> UInt64(UInt64.bitWidth - zeros)
        return rounded(bits, isInexact: low << UInt64(zeros) != 0, binaryPoint: width - zeros + power)
    }

    /// `significand / 10^power` for a power up to 27. With the highest bit of both set, the significand and `5^power`
    /// are less than a factor of two apart, and halving the significand when it is the larger brings their ratio
    /// into [1/2, 1), so its first 64 bits are one division of 128 bits by 64 whose quotient fits.
    private static func quotient(_ significand: UInt64, powerOfTen power: Int) -> Double {
        let five = powersOfFive[power]
        let divisor = five << UInt64(five.leadingZeroBitCount)
        let dividend = significand << UInt64(significand.leadingZeroBitCount)
        let isHalved = dividend >= divisor
        let wide = isHalved ? (high: dividend >> 1, low: dividend << 63) : (high: dividend, low: 0)
        let (bits, remainder) = divisor.dividingFullWidth(wide)
        let binaryPoint = five.leadingZeroBitCount - significand.leadingZeroBitCount - power + (isHalved ? 1 : 0)
        return rounded(bits, isInexact: remainder != 0, binaryPoint: binaryPoint)
    }

    /// `numerator × 10^exponent` as a ratio of two integers, divided and rounded. The callers bound both: the
    /// numerator has at most 769 digits and the exponent is within ±1,200, so neither integer passes 4,000 bits.
    private static func ratio(_ numerator: inout BigNatural, _ exponent: Int) -> Double {
        var denominator = BigNatural(1)
        numerator.multiplyByPowerOfTen(exponent)
        denominator.multiplyByPowerOfTen(-exponent)
        // The value is `ratio × 2^binaryPoint`, with the ratio brought into [1/2, 1): two integers of the same
        // width are less than a factor of two apart, and doubling the denominator settles which side of one.
        var binaryPoint = numerator.bitWidth - denominator.bitWidth
        numerator.shiftLeft(-binaryPoint)
        denominator.shiftLeft(binaryPoint)
        if numerator >= denominator {
            denominator.shiftLeft(1)
            binaryPoint += 1
        }
        let quotient = BigNatural.quotientBits(&numerator, &denominator)
        return rounded(quotient.bits, isInexact: quotient.isInexact, binaryPoint: binaryPoint)
    }

    /// The `Double` nearest `0.bits… × 2^binaryPoint`, a tie going to the even one. The highest of the 64 `bits` is
    /// set, and `isInexact` says that the number has set bits after them.
    private static func rounded(_ bits: UInt64, isInexact: Bool, binaryPoint: Int) -> Double {
        // A normal double keeps 53 of the 64 bits. A subnormal keeps those worth 2^-1074 or more, and none when
        // the number is below half of that.
        let dropped = max(UInt64.bitWidth - Double.significandBitCount - 1, subnormalPoint - binaryPoint)
        guard dropped <= UInt64.bitWidth else {
            return 0
        }
        // Shifting by all 64 bits gives zero, so every bit is then in the remainder.
        let keptBits = bits >> UInt64(dropped)
        let remainder = bits &- (keptBits << UInt64(dropped))
        let half = UInt64(1) << UInt64(dropped - 1)
        let roundsUp = remainder > half || (remainder == half && (isInexact || keptBits & 1 == 1))
        // At most 2^53, which a double holds exactly; scaling it by a power of two is exact, or infinite.
        let significand = Double(keptBits &+ (roundsUp ? 1 : 0))
        return Double(sign: .plus, exponent: binaryPoint + dropped - UInt64.bitWidth, significand: significand)
    }
}
