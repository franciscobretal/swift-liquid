/// A natural number of any size, with the few operations reading a decimal as a `Double` takes.
///
/// No operation traps: carries are taken from the overflow each step reports, and where a caller breaks what an
/// operation asks of it the result is a wrong number. Every size here is bounded by the caller: ``DecimalDouble``
/// builds numbers of at most a few thousand bits.
struct BigNatural {
    /// The number in base 2^64, least significant limb first. The last limb is never zero, so zero has none.
    private var limbs: [UInt64] = []

    private static let limbBits = UInt64.bitWidth
    /// The most decimal digits whose value always fits a limb.
    private static let digitsPerLimb = 19
    /// `10^0` through `10^19`, every power of ten a limb holds.
    private static let powersOfTen: [UInt64] = (0...19).reduce(into: []) { powers, _ in
        powers.append((powers.last ?? 1) &* (powers.isEmpty ? 1 : 10))
    }
    /// Limbs reserved past those a number takes when it is built, so that a shift by a limb or so stays in place.
    private static let spareLimbs = 3
    /// More corrections than the estimate of a quotient ever needs, which is four.
    private static let maxCorrections = 8

    /// A number that fits a machine word.
    init(_ value: UInt64) {
        limbs = value == 0 ? [] : [value]
    }

    /// The number `digits` write in decimal. They are ASCII digits, which the caller has checked.
    init(decimalDigits digits: [UInt8]) {
        limbs.reserveCapacity(digits.count / Self.digitsPerLimb + Self.spareLimbs)
        var start = 0
        while start < digits.count {
            let end = min(start + Self.digitsPerLimb, digits.count)
            // At most 19 digits: below 10^19, which fits a limb.
            let chunk = digits[start..<end].reduce(UInt64(0)) { $0 &* 10 &+ UInt64($1 &- ASCII.zero) }
            multiply(by: Self.powersOfTen[end - start], adding: chunk)
            start = end
        }
    }

    var isZero: Bool {
        limbs.isEmpty
    }

    /// How many bits the number takes: the position of its highest set bit, counted from one. Zero takes none.
    var bitWidth: Int {
        limbs.count * Self.limbBits - leadingZeroBitCount
    }

    /// The zero bits above the highest set bit of the highest limb; none for zero.
    private var leadingZeroBitCount: Int {
        limbs.last?.leadingZeroBitCount ?? 0
    }

    /// The limb worth `2^(64 × index)`, zero past the highest.
    private func limb(_ index: Int) -> UInt64 {
        limbs.indices.contains(index) ? limbs[index] : 0
    }

    /// Multiplies by `factor` and adds `addend`.
    mutating func multiply(by factor: UInt64, adding addend: UInt64 = 0) {
        var carry = addend
        for index in limbs.indices {
            let product = limbs[index].multipliedFullWidth(by: factor)
            let sum = product.low.addingReportingOverflow(carry)
            limbs[index] = sum.partialValue
            // The high half of a product of two limbs is at most 2^64 - 2, so one more fits.
            carry = product.high &+ (sum.overflow ? 1 : 0)
        }
        if carry != 0 {
            limbs.append(carry)
        }
        dropLeadingZeros()
    }

    /// Multiplies by `10^power`; a `power` below one leaves the number as it is.
    mutating func multiplyByPowerOfTen(_ power: Int) {
        // Nineteen digits more take at most a limb more.
        limbs.reserveCapacity(limbs.count + max(power, 0) / Self.digitsPerLimb + Self.spareLimbs)
        var remaining = power
        while remaining >= Self.digitsPerLimb {
            multiply(by: Self.powersOfTen[Self.digitsPerLimb])
            remaining -= Self.digitsPerLimb
        }
        if remaining > 0 {
            multiply(by: Self.powersOfTen[remaining])
        }
    }

    /// Multiplies by `2^bits`; a count below one leaves the number as it is.
    mutating func shiftLeft(_ bits: Int) {
        guard bits > 0, !limbs.isEmpty else {
            return
        }
        let (whole, part) = bits.quotientAndRemainder(dividingBy: Self.limbBits)
        limbs.reserveCapacity(limbs.count + whole + 1)
        var carry: UInt64 = 0
        for index in limbs.indices {
            let limb = limbs[index]
            limbs[index] = limb << part | carry
            // Shifting by all 64 bits gives zero: a shift of whole limbs carries nothing.
            carry = limb >> (Self.limbBits - part)
        }
        if carry != 0 {
            limbs.append(carry)
        }
        limbs.insert(contentsOf: repeatElement(0, count: whole), at: 0)
    }

    /// Subtracts `other × factor`, which the caller has checked is not above this number; a larger one leaves the
    /// difference modulo a power of two, never a trap.
    mutating func subtract(_ other: BigNatural, times factor: UInt64 = 1) {
        var carry: UInt64 = 0
        var borrow: UInt64 = 0
        for index in limbs.indices {
            let product = other.limb(index).multipliedFullWidth(by: factor)
            let taken = product.low.addingReportingOverflow(carry)
            // The high half of a product of two limbs is at most 2^64 - 2, so one more fits.
            carry = product.high &+ (taken.overflow ? 1 : 0)
            let partial = limbs[index].subtractingReportingOverflow(taken.partialValue)
            let difference = partial.partialValue.subtractingReportingOverflow(borrow)
            limbs[index] = difference.partialValue
            borrow = partial.overflow || difference.overflow ? 1 : 0
        }
        dropLeadingZeros()
    }

    /// The first 64 bits after the binary point of `numerator / denominator`, which is `numerator × 2^64 /
    /// denominator` rounded down, and whether any bit after them is set. Both numbers are used up. The numerator is
    /// below the denominator, which the caller has checked; one that is not gives other bits, never a trap.
    ///
    /// Both are shifted until the denominator's highest bit is the top of a limb. Then its highest limb and the limb
    /// of the numerator beside it give the quotient or up to four less, never more, because the estimate divides by
    /// one more than the denominator's limb. Multiplying back and subtracting leaves the exact remainder, which says
    /// how many to add.
    static func quotientBits(
        _ numerator: inout BigNatural, _ denominator: inout BigNatural
    ) -> (bits: UInt64, isInexact: Bool) {
        let zeros = denominator.leadingZeroBitCount
        denominator.shiftLeft(zeros)
        numerator.shiftLeft(zeros + limbBits)
        let top = denominator.limbs.count - 1
        var bits = estimate(numerator.limb(top + 1), over: denominator.limb(top))
        numerator.subtract(denominator, times: bits)
        for _ in 0..<maxCorrections where numerator >= denominator {
            numerator.subtract(denominator)
            bits &+= 1
        }
        return (bits, !numerator.isZero)
    }

    /// `high × 2^64 / (divisor + 1)` rounded down, which fits a limb when `high` is not above `divisor`, as the
    /// highest limbs of a number and of a larger one are; `high` itself otherwise.
    private static func estimate(_ high: UInt64, over divisor: UInt64) -> UInt64 {
        guard divisor < .max, high <= divisor else {
            return high
        }
        return (divisor &+ 1).dividingFullWidth((high: high, low: 0)).quotient
    }

    private mutating func dropLeadingZeros() {
        while limbs.last == 0 {
            limbs.removeLast()
        }
    }
}

extension BigNatural: Comparable {
    static func < (left: BigNatural, right: BigNatural) -> Bool {
        guard left.limbs.count == right.limbs.count else {
            return left.limbs.count < right.limbs.count
        }
        for index in left.limbs.indices.reversed() where left.limbs[index] != right.limbs[index] {
            return left.limbs[index] < right.limbs[index]
        }
        return false
    }
}
