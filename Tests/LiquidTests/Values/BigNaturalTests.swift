import LiquidTestSupport
import Testing

@testable import Liquid

/// The whole-number arithmetic behind reading a decimal as a `Double`.
@Suite("Big naturals")
struct BigNaturalTests {
    private func natural(_ digits: String) -> BigNatural {
        BigNatural(decimalDigits: Array(digits.utf8))
    }

    private func quotientBits(_ numerator: BigNatural, _ denominator: BigNatural) -> (bits: UInt64, isInexact: Bool) {
        var (numerator, denominator) = (numerator, denominator)
        return BigNatural.quotientBits(&numerator, &denominator)
    }

    @Test func decimalDigitsWriteTheSameNumberAsAWord() {
        #expect(natural("0") == BigNatural(0))
        #expect(natural("") == BigNatural(0))
        #expect(natural("000") == BigNatural(0))
        #expect(natural("7") == BigNatural(7))
        #expect(natural("999999999") == BigNatural(999_999_999))
        #expect(natural("1000000000") == BigNatural(1_000_000_000))
        #expect(natural("4294967296") == BigNatural(1 << 32))
        #expect(natural("9999999999999999999") == BigNatural(9_999_999_999_999_999_999))
        #expect(natural("10000000000000000000") == BigNatural(10_000_000_000_000_000_000))
        #expect(natural("18446744073709551615") == BigNatural(.max))
        #expect(natural("00018446744073709551615") == BigNatural(.max))
    }

    @Test func zeroHasNoBits() {
        #expect(BigNatural(0).isZero)
        #expect(BigNatural(0).bitWidth == 0)
        #expect(!BigNatural(1).isZero)
        #expect(natural("0").isZero)
    }

    @Test func bitWidthIsThePositionOfTheHighestBit() {
        #expect(BigNatural(1).bitWidth == 1)
        #expect(BigNatural(255).bitWidth == 8)
        #expect(BigNatural(256).bitWidth == 9)
        #expect(BigNatural(1 << 32).bitWidth == 33)
        #expect(BigNatural(.max).bitWidth == 64)
        #expect(natural("18446744073709551616").bitWidth == 65)
        #expect(natural("1" + String(repeating: "0", count: 300)).bitWidth == 997)
    }

    @Test func multiplyingCarriesAcrossLimbs() {
        var number = BigNatural(.max)
        number.multiply(by: 10, adding: 9)
        #expect(number == natural("184467440737095516159"))
        number.multiply(by: .max, adding: .max)
        #expect(number == natural("3402823669209384634449278633580586598400"))
        var zero = BigNatural(0)
        zero.multiply(by: 10)
        #expect(zero.isZero)
        zero.multiply(by: 10, adding: 3)
        #expect(zero == BigNatural(3))
        var cleared = BigNatural(.max)
        cleared.multiply(by: 0)
        #expect(cleared.isZero)
    }

    @Test(arguments: [0, 1, 8, 9, 10, 18, 19, 20, 27, 38, 39, 100, 400])
    func powersOfTenAppendZeros(power: Int) {
        var number = BigNatural(123)
        number.multiplyByPowerOfTen(power)
        #expect(number == natural("123" + String(repeating: "0", count: power)))
    }

    @Test func aPowerOfTenBelowOneChangesNothing() {
        var number = BigNatural(123)
        number.multiplyByPowerOfTen(-5)
        #expect(number == BigNatural(123))
        number.multiplyByPowerOfTen(.min)
        #expect(number == BigNatural(123))
    }

    @Test func shiftingLeftMultipliesByAPowerOfTwo() {
        var number = BigNatural(1)
        number.shiftLeft(64)
        #expect(number == natural("18446744073709551616"))
        number.shiftLeft(1)
        #expect(number == natural("36893488147419103232"))
        var odd = BigNatural(0xDEAD_BEEF_CAFE_F00D)
        odd.shiftLeft(37)
        #expect(odd == natural("2205302976645213041013446148096"))
        #expect(odd.bitWidth == 101)
        var unchanged = BigNatural(5)
        unchanged.shiftLeft(0)
        unchanged.shiftLeft(-3)
        #expect(unchanged == BigNatural(5))
        var zero = BigNatural(0)
        zero.shiftLeft(100)
        #expect(zero.isZero)
    }

    @Test func subtractingBorrowsAcrossLimbs() {
        var number = natural("18446744073709551616")
        number.subtract(BigNatural(1))
        #expect(number == BigNatural(.max))
        number.subtract(BigNatural(.max))
        #expect(number.isZero)
        var large = natural("340282366920938463463374607431768211456")
        large.subtract(natural("18446744073709551617"))
        #expect(large == natural("340282366920938463444927863358058659839"))
        large.subtract(BigNatural(0))
        #expect(large == natural("340282366920938463444927863358058659839"))
        // (2^64 + 1) × (2^64 - 2) is one less than what is left.
        large.subtract(natural("18446744073709551617"), times: 18_446_744_073_709_551_614)
        #expect(large == BigNatural(1))
        large.subtract(BigNatural(3), times: 0)
        #expect(large == BigNatural(1))
        var product = natural("55340232221128654845")
        product.subtract(BigNatural(.max), times: 3)
        #expect(product.isZero)
    }

    /// The caller subtracts only a number that is not larger; a larger one wraps and never traps.
    @Test func subtractingALargerNumberDoesNotTrap() {
        var small = BigNatural(1)
        small.subtract(BigNatural(2))
        #expect(small == BigNatural(.max))
        var smaller = BigNatural(1)
        smaller.subtract(natural("18446744073709551616"))
        #expect(smaller == BigNatural(1))
    }

    @Test func numbersCompareByValue() {
        #expect(BigNatural(0) < BigNatural(1))
        #expect(BigNatural(1) < BigNatural(2))
        #expect(BigNatural(.max) < natural("18446744073709551616"))
        #expect(natural("18446744073709551616") < natural("18446744073709551617"))
        #expect(natural("18446744073709551617") < natural("36893488147419103232"))
        #expect(!(natural("36893488147419103232") < natural("18446744073709551617")))
        #expect(!(BigNatural(7) < BigNatural(7)))
        #expect(BigNatural(7) >= BigNatural(7))
        #expect(natural("4294967296") > BigNatural(4_294_967_295))
    }

    /// `numerator × 2^64 / denominator` rounded down, and whether it was rounded, computed apart.
    private static let quotients: [(String, String, UInt64, Bool)] = [
        ("1", "2", 0x8000000000000000, false),
        ("1", "3", 0x5555555555555555, true),
        ("2", "3", 0xAAAAAAAAAAAAAAAA, true),
        ("1000000000000000000", "10000000000000000000", 0x1999999999999999, true),
        ("18446744073709551614", "18446744073709551615", 0xFFFFFFFFFFFFFFFE, true),
        ("1", "18446744073709551615", 0x0000000000000001, true),
        ("0", "7", 0x0000000000000000, false),
        ("1000000000000000000000000000000", "10000000000000000000000000000000", 0x1999999999999999, true),
        ("1000000000000000000000000000001", "3000000000000000000000000000000", 0x5555555555555555, true),
        (
            "170141183460469231731687303715884105728", "340282366920938463463374607431768211455", 0x8000000000000000,
            true
        ),
        (
            "340282366920938463463374607431768211454", "340282366920938463463374607431768211455", 0xFFFFFFFFFFFFFFFF,
            true
        ),
        ("18446744073709551616", "340282366920938463463374607431768211455", 0x0000000000000001, true),
        (
            "7888609052210118054117285652827862296732064351090230047702789306640625",
            "10000000000000000000000000000000000000000000000000000000000000000000000", 0xC9F2C9CD04674EDE, true
        ),
        (
            "1606938044258990275541962092341162602522202993782792835301375",
            "1606938044258990275541962092341162602522202993782792835301376", 0xFFFFFFFFFFFFFFFF, true
        ),
        ("18446744073709551617", "36893488147419103235", 0x7FFFFFFFFFFFFFFF, true),
        (
            "369988485035126972924700782451696644186473100389722973815184405301748249",
            "77037197775489434122239117703397092741524065928615527809597551822662353515625", 0x000050938C1DAE59, true
        ),
        (
            "1",
            "1000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
            0x0000000000000000, true
        ),
        (
            "999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999",
            "1000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
            0xFFFFFFFFFFFFFFFF, true
        ),
        (
            "3138550867693340381917894711603833208051177722232017256448",
            "6277101735386680763495507056286727952638980837032266313785", 0x8000000000000000, true
        ),
        (
            "306560553438742571368590922367742634550", "575229253879132395261474502187449434265", 0x886E83836D97E653,
            true
        ),
        ("25470487909927708072", "27099540641874303359", 0xF09C640AF48C3480, true),
        ("999489779692133152", "4599339987076239173", 0x37A1BB193F252E86, true),
        (
            "162761605660351737762762480337382142323944418923031384395793380539465234502280980609501797035923458187320872085957051047787808706728209835832324149552",
            "432874536504163895313117277869604240023078636382505486980749408549311774105072045742641165838523413589938901697557293206630624091333163830864060885021",
            0x6041A771C8B32EE8, true
        ),
        (
            "122906565637429245272140853938403077975", "235013275814567195462352087642770888301", 0x85E1D411A384FBDA,
            true
        ),
        (
            "185282048298801006922442959829102156682860020615423243487018114538938579965486624450055023483312362576723794126780771844221563920559483988753916789863",
            "216116585218880919026952063862353070911627485663761597198070626902468465118048180557716408785488901243698657693561708334779823440198839579841969002625",
            0xDB799EB39F00C91E, true
        ),
        ("906296240232411726", "3337375469626434877", 0x4584ED86C397DA00, true),
        ("17377641393434545604", "22986244129067364627", 0xC18955192FD9351D, true),
        (
            "692786752874502370392324656287294405320366851679420303366740",
            "745566543826270182703338709497430783700555869719695507779675", 0xEDE09B54F03354BC, true
        ),
        (
            "207853841940762485079296046286474521332", "332912359385505293463951914003937144809", 0x9FD56754E4C4B1EE,
            true
        ),
        (
            "234900177598877030971512573924395986342202197334427538124496",
            "876927475181838023348322027195262838763291478440819284230925", 0x4492F33795CA38E7, true
        ),
        ("603599966193662447", "16898496783903297453", 0x0924E3EB64924EED, true),
    ]

    @Test func quotientBitsAreTheFirst64OfTheRatio() {
        for (numerator, denominator, bits, isInexact) in Self.quotients {
            let quotient = quotientBits(natural(numerator), natural(denominator))
            #expect(quotient.bits == bits, "\(numerator) / \(denominator)")
            #expect(quotient.isInexact == isInexact, "\(numerator) / \(denominator)")
        }
    }

    /// Every pair of words: the quotient is one division of a word pair by a word.
    @Test func quotientBitsOfWordsAreTheirDivision() {
        var generator = SplitMix64(seed: 0xB16_0A7)
        for _ in 0..<20_000 {
            let divisor = generator.next() >> (generator.next() % 64) | 1
            let dividend = generator.next() % divisor
            let expected = divisor.dividingFullWidth((high: dividend, low: 0))
            let quotient = quotientBits(BigNatural(dividend), BigNatural(divisor))
            #expect(quotient.bits == expected.quotient, "\(dividend) / \(divisor)")
            #expect(quotient.isInexact == (expected.remainder != 0), "\(dividend) / \(divisor)")
        }
    }

    /// The caller divides only by a larger number; anything else gives some bits and never traps.
    @Test func quotientBitsOfANumberThatIsNotSmallerDoNotTrap() {
        _ = quotientBits(BigNatural(5), BigNatural(0))
        _ = quotientBits(BigNatural(0), BigNatural(0))
        _ = quotientBits(BigNatural(5), BigNatural(5))
        _ = quotientBits(BigNatural(.max), BigNatural(1))
        _ = quotientBits(natural("340282366920938463463374607431768211456"), BigNatural(3))
        _ = quotientBits(natural("340282366920938463463374607431768211456"), BigNatural(.max))
        #expect(quotientBits(BigNatural(0), BigNatural(7)) == (0, false))
    }
}
