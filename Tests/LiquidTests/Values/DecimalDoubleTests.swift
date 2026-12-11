import LiquidTestSupport
import Testing

@testable import Liquid

/// Decimal text becomes the nearest `Double` by the library's own arithmetic, for every number, among them those the
/// standard library's parser traps on.
@Suite("Decimal to double")
struct DecimalDoubleTests {
    private func nearest(_ digits: String, _ exponent: Int, isNegative: Bool = false) -> Double? {
        DecimalDouble.nearest(digits: Array(digits.utf8), exponent: exponent, isNegative: isNegative)
    }

    private func nearest(decimal text: String) -> Double? {
        DecimalDouble.nearest(decimal: ArraySlice(text.utf8))
    }

    // MARK: The numbers the standard library traps on

    @Test func numbersThatTrapTheStandardLibraryAreRead() {
        #expect(nearest(decimal: TrappingDecimals.long)?.bitPattern == TrappingDecimals.longValue.bitPattern)
        #expect(nearest(decimal: "-" + TrappingDecimals.long) == -TrappingDecimals.longValue)
        #expect(nearest(decimal: TrappingDecimals.short)?.bitPattern == TrappingDecimals.shortValue.bitPattern)
        #expect(nearest(decimal: "-" + TrappingDecimals.short) == -TrappingDecimals.shortValue)
    }

    /// The same digits with the point moved, as the JSON reader writes them: `0.digits1 × 10^150` trapped too.
    @Test func theSameDigitsAtOtherExponentsAreRead() {
        let digits = TrappingDecimals.long.filter { $0 != "." }
        #expect(nearest(digits, -14) == TrappingDecimals.longValue)
        #expect(nearest(String(digits.prefix(163)) + "1", -14) == TrappingDecimals.longValue)
        #expect(nearest(digits, -164) == 0.9223388888888889)
        #expect(nearest(digits, 400) == .infinity)
        #expect(nearest(digits, -600) == 0)
        let short = TrappingDecimals.short.filter { $0 != "." }
        #expect(nearest(short, -14) == TrappingDecimals.shortValue)
        #expect(nearest(short, -58) == 0.9192734055824029)
    }

    /// Every count of digits whose division the standard library sizes short, with each count of fraction digits
    /// that fills it.
    @Test func everyNumberOfTheTrappingShapeIsReadAsItsDigitsSay() {
        var generator = SplitMix64(seed: 0xDEC1_3A1)
        for count in [29, 58, 106, 164, 250, 453, 481, 767] {
            for places in [14, 69, 83, 138, 152, 193, 207, 262, 276, 317, 331, 386] where abs(count - places) < 300 {
                let digits = "9" + Self.digits(count - 1, &generator)
                // The first 17 digits, read apart, are within two units in the last place of the whole number.
                let leading = Double(String(digits.prefix(17)) + "e\(count - 17 - places)") ?? .nan
                let value = nearest(digits, -places) ?? .nan
                #expect(abs(value - leading) <= 2 * leading.ulp, "\(digits)e-\(places)")
            }
        }
    }

    /// Bits computed apart: these fail when fewer than 768 digits are kept or a quotient is corrected too little.
    @Test func decimalsReadToTheBitsExactArithmeticGives() {
        for (digits, exponent, bits) in ExactDecimals.cases {
            #expect(nearest(digits, exponent)?.bitPattern == bits, "\(digits)e\(exponent)")
            let negative = nearest(digits, exponent, isNegative: true)?.bitPattern
            #expect(negative == bits | 1 << 63, "-\(digits)e\(exponent)")
        }
    }

    // MARK: Rounding

    @Test func tiesGoToTheEvenDouble() {
        #expect(nearest("9007199254740993", 0) == 9_007_199_254_740_992)
        #expect(nearest("9007199254740995", 0) == 9_007_199_254_740_996)
        #expect(nearest("90071992547409930", -1) == 9_007_199_254_740_992)
        #expect(nearest("90071992547409931", -1) == 9_007_199_254_740_994)
        #expect(nearest("90071992547409929", -1) == 9_007_199_254_740_992)
        #expect(nearest("9007199254740993", 30) == 9.007199254740993e45)
        #expect(nearest("18014398509481986", 0) == 18_014_398_509_481_984)
        #expect(nearest("18014398509481990", 0) == 18_014_398_509_481_992)
        // 2^-1 + 2^-54, a tie with 54 digits, and its neighbours.
        let tie = "500000000000000055511151231257827021181583404541015625"
        #expect(nearest(tie, -54) == 0.5)
        #expect(nearest(tie + "000000000000000000000001", -78) == 0.5.nextUp)
        #expect(nearest("500000000000000055511151231257827021181583404541015624", -54) == 0.5)
        #expect(nearest("500000000000000166533453693773481063544750213623046875", -54) == 0.5.nextUp.nextUp)
    }

    /// Digits past the 768 kept still decide a tie: any nonzero one rounds up, and zeros leave it a tie.
    @Test func digitsPastThoseKeptBreakTies() {
        let padding = String(repeating: "0", count: 900)
        #expect(nearest("9007199254740993" + padding, -900) == 9_007_199_254_740_992)
        #expect(nearest("9007199254740993" + padding + "1", -901) == 9_007_199_254_740_994)
        #expect(nearest("9007199254740992" + String(repeating: "9", count: 900), -900) == 9_007_199_254_740_992)
        #expect(nearest(String(repeating: "1", count: 20_000), -20_000) == 0.1111111111111111)
        #expect(nearest(decimal: "1." + padding + "1") == 1)
    }

    @Test func theLargestNumbersRoundToTheGreatestDoubleOrInfinity() {
        #expect(nearest("17976931348623157", 292) == .greatestFiniteMagnitude)
        #expect(nearest("17976931348623158", 292) == .greatestFiniteMagnitude)
        #expect(nearest("17976931348623159", 292) == .infinity)
        // The tie between the greatest double and 2^1024 goes up, to infinity; one less stays finite.
        #expect(nearest(Self.greatestTie + "7792", 0) == .infinity)
        #expect(nearest(Self.greatestTie + "7791", 0) == .greatestFiniteMagnitude)
        #expect(nearest(Self.greatestTie + "7792", -1) == 1.7976931348623158e307)
        #expect(nearest("1", 308) == 1e308)
        #expect(nearest("1", 309) == .infinity)
        #expect(nearest("1", 400) == .infinity)
        #expect(nearest("1", 401) == .infinity)
        #expect(nearest("1", .max) == .infinity)
        #expect(nearest(String(repeating: "9", count: 400), 0) == .infinity)
        #expect(nearest(String(repeating: "9", count: 20_000), 0) == .infinity)
        #expect(nearest("1", 309, isNegative: true) == -.infinity)
        #expect(nearest(String(repeating: "9", count: 308), 0) == 1e308)
    }

    /// `2^1024 - 2^970`, halfway between the greatest double and the power of two past it, less its last four digits.
    private static let greatestTie =
        "1797693134862315807937289714053034150799341327100378269361737789804449682927647509466490179775872070"
        + "9633028641669288791094655554785194040263065748867150582068190890200070838367627385484581771153176447"
        + "5730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904"
        + "17449"

    @Test func theSmallestNumbersRoundToSubnormalsOrZero() {
        #expect(nearest("22250738585072014", -324) == .leastNormalMagnitude)
        #expect(nearest("22250738585072011", -324) == Double.leastNormalMagnitude.nextDown)
        #expect(nearest("49406564584124654", -340) == .leastNonzeroMagnitude)
        #expect(nearest("5", -324) == .leastNonzeroMagnitude)
        #expect(nearest("24703282292062328", -340) == .leastNonzeroMagnitude)
        #expect(nearest("24703282292062327", -340) == 0)
        #expect(nearest("74109846876186981", -340) == .leastNonzeroMagnitude)
        #expect(nearest("74109846876186982", -340) == Double.leastNonzeroMagnitude * 2)
        #expect(nearest("3", -324) == .leastNonzeroMagnitude)
        #expect(nearest("2", -324) == 0)
        #expect(nearest("1", -324) == 0)
        #expect(nearest("1", -400) == 0)
        #expect(nearest("1", -421) == 0)
        #expect(nearest("1", .min) == 0)
        #expect(nearest("12345678901234567890123", -500) == 0)
        // 1e-310 and 1.2345678901233e-311, by their bits: Linux toolchains reject subnormal literals.
        #expect(nearest("1", -310) == Double(bitPattern: 0x1_2688_B70E_62B))
        #expect(nearest("12345678901234567890123", -333) == Double(bitPattern: 0x245_CBAE_C7BA))
    }

    @Test func zeroKeepsItsSign() {
        #expect(nearest("0", 0)?.sign == .plus)
        #expect(nearest("0", 0, isNegative: true)?.sign == .minus)
        #expect(nearest("0000", 999, isNegative: true)?.sign == .minus)
        #expect(nearest(decimal: "-0.0")?.sign == .minus)
        #expect(nearest(decimal: "-0.0") == 0)
        #expect(nearest("1", -400, isNegative: true)?.sign == .minus)
        #expect(nearest(String(repeating: "0", count: 30), 5) == 0)
        #expect(DecimalDouble.nearest(significand: 0, exponent: 5, isNegative: true).sign == .minus)
    }

    @Test func leadingZerosAndExponentsOfAnySizeAreRead() {
        #expect(nearest("00012", 0) == 12)
        #expect(nearest(String(repeating: "0", count: 5_000) + "125", -2) == 1.25)
        #expect(nearest("1" + String(repeating: "0", count: 5_000), -5_000) == 1)
        #expect(nearest(String(repeating: "0", count: 100) + "12345678901234567890123", -3) == 1.2345678901234567e19)
        #expect(nearest(decimal: "0." + String(repeating: "0", count: 5_000) + "1") == 0)
        #expect(nearest(decimal: "0." + String(repeating: "0", count: 30) + "25") == 2.5e-31)
    }

    @Test func zerosAtTheEndOnlyMoveThePoint() {
        let zeros = String(repeating: "0", count: 1_000)
        #expect(nearest("1" + zeros, -1_000) == 1)
        #expect(nearest("15" + zeros, -1_001) == 1.5)
        #expect(nearest("9007199254740993" + zeros, -1_000) == 9_007_199_254_740_992)
        #expect(nearest("12345678901234567890123" + zeros, -1_000) == 1.2345678901234568e22)
        #expect(nearest("1" + zeros, -700) == 1e300)
        #expect(nearest("1" + zeros, 0) == .infinity)
        #expect(nearest(decimal: "1.5" + zeros) == 1.5)
        #expect(nearest(decimal: "0.1" + zeros) == 0.1)
    }

    // MARK: The three ways in

    @Test func significandsWithAPowerOfTen() {
        #expect(DecimalDouble.nearest(significand: 15, exponent: -1) == 1.5)
        #expect(DecimalDouble.nearest(significand: 15, exponent: -1, isNegative: true) == -1.5)
        #expect(DecimalDouble.nearest(significand: 1, exponent: 0) == 1)
        #expect(DecimalDouble.nearest(significand: 1, exponent: 27) == 1e27)
        #expect(DecimalDouble.nearest(significand: 1, exponent: -27) == 1e-27)
        #expect(DecimalDouble.nearest(significand: 1, exponent: 28) == 1e28)
        #expect(DecimalDouble.nearest(significand: 1, exponent: -28) == 1e-28)
        #expect(DecimalDouble.nearest(significand: 1, exponent: 400) == .infinity)
        #expect(DecimalDouble.nearest(significand: 1, exponent: -400) == 0)
        #expect(DecimalDouble.nearest(significand: .max, exponent: 0) == 0x1p64)
        #expect(DecimalDouble.nearest(significand: .max, exponent: 27) == 1.8446744073709552e46)
        #expect(DecimalDouble.nearest(significand: .max, exponent: -27) == 1.8446744073709552e-8)
        #expect(DecimalDouble.nearest(significand: .max, exponent: -420) == 0)
        #expect(DecimalDouble.nearest(significand: .max, exponent: -343) == 0)
        #expect(DecimalDouble.nearest(significand: .max, exponent: -342) == Double.leastNonzeroMagnitude * 4)
        #expect(DecimalDouble.nearest(significand: .max, exponent: 288) == 1.8446744073709552e307)
        #expect(DecimalDouble.nearest(significand: .max, exponent: 289) == .infinity)
        #expect(DecimalDouble.nearest(significand: 9_007_199_254_740_993, exponent: 0) == 9_007_199_254_740_992)
        #expect(DecimalDouble.nearest(significand: 9_007_199_254_740_993, exponent: 1) == 90_071_992_547_409_936)
        #expect(DecimalDouble.nearest(significand: 3, exponent: -1) == 0.3)
        #expect(DecimalDouble.nearest(significand: 1, exponent: .max) == .infinity)
        #expect(DecimalDouble.nearest(significand: 1, exponent: .min) == 0)
    }

    @Test func decimalText() {
        #expect(nearest(decimal: "1.25") == 1.25)
        #expect(nearest(decimal: "-1.25") == -1.25)
        #expect(nearest(decimal: "12") == 12)
        #expect(nearest(decimal: "-12") == -12)
        #expect(nearest(decimal: "0.1") == 0.1)
        #expect(nearest(decimal: "007.50") == 7.5)
        #expect(nearest(decimal: "12345678901234567890.5") == 12_345_678_901_234_567_890.5)
        #expect(nearest(decimal: "9223372036854775808") == 0x1p63)
    }

    @Test(arguments: [
        "", "-", ".", "-.", "1.", ".5", "-.5", "1.2.3", "1..2", "1x", "x", "1.x", "+1", "1e5", " 1", "--1", "1-",
    ])
    func textThatIsNotADecimalIsNotRead(text: String) {
        #expect(nearest(decimal: text) == nil)
    }

    @Test func digitsThatAreNotDigitsAreNotRead() {
        #expect(nearest("", 0) == nil)
        #expect(nearest("12a", 0) == nil)
        #expect(nearest("1.5", 0) == nil)
        #expect(nearest("-1", 0) == nil)
        #expect(nearest(String(repeating: "1", count: 900) + "x", 0) == nil)
    }

    // MARK: Against the standard library

    private static func digit(_ generator: inout SplitMix64) -> Character {
        Character(Unicode.Scalar(UInt8(ascii: "0") + UInt8(generator.next() % 10)))
    }

    private static func digits(_ count: Int, _ generator: inout SplitMix64) -> String {
        String((0..<count).map { _ in digit(&generator) })
    }

    /// Checks one number against `Double(_:)`, unless the standard library may trap on it.
    private func expectAsTheStandardLibrary(_ digits: String, _ exponent: Int) {
        let significant = digits.drop { $0 == "0" }.count
        guard !TrappingDecimals.mayTrap(significantDigits: min(significant, 768)) else {
            return
        }
        let expected = Double("\(digits)e\(exponent)") ?? .nan
        #expect(nearest(digits, exponent)?.bitPattern == expected.bitPattern, "\(digits)e\(exponent)")
        let negative = nearest(digits, exponent, isNegative: true)
        #expect(negative?.bitPattern == (-expected).bitPattern, "-\(digits)e\(exponent)")
    }

    private static let edges: [(String, Int)] = [
        ("0", 0), ("1", 0), ("1", 22), ("1", 23), ("1", -22), ("1", -23), ("9007199254740992", 0),
        ("9007199254740993", 0), ("9007199254740994", 0), ("9007199254740995", 0), ("18446744073709551615", 0),
        ("18446744073709551616", 0), ("9999999999999999999", 0), ("10000000000000000000", 0),
        ("17976931348623157", 292), ("17976931348623158", 292), ("17976931348623159", 292),
        ("22250738585072011", -324), ("22250738585072012", -324), ("22250738585072014", -324),
        ("49406564584124654", -340), ("24703282292062327", -340), ("24703282292062328", -340),
        ("4", -324), ("5", -324), ("7", -324), ("8", -324), ("1", -323), ("3", -1), ("1", -1), ("7", -1),
        ("30000000000000004", -17), ("123456789012345678", -3), ("8589973459", -15), ("1", 308), ("1", 309),
        ("2", 308), ("1", -400), ("1", 400), ("89255", -22), ("1448997445238699", 4), ("6", 27), ("6", -27),
        ("6", 28), ("6", -28), ("123", -27), ("123", 27),
    ]

    @Test func edgesReadAsTheStandardLibraryReadsThem() {
        for (digits, exponent) in Self.edges {
            expectAsTheStandardLibrary(digits, exponent)
        }
    }

    /// Every power of ten a `Double` reaches, and the doubles beside each, from their 17 digits.
    @Test func powersOfTenReadAsTheStandardLibraryReadsThem() {
        for exponent in -345...310 {
            expectAsTheStandardLibrary("1", exponent)
            expectAsTheStandardLibrary("99999999999999999", exponent - 17)
            expectAsTheStandardLibrary("10000000000000001", exponent - 16)
        }
    }

    @Test func randomNumbersOfFewDigitsReadAsTheStandardLibraryReadsThem() {
        var generator = SplitMix64(seed: 0xDEC1_3A2)
        for _ in 0..<20_000 {
            let count = 1 + Int(generator.next() % 21)
            let exponent = Int(generator.next() % 61) - 30 - (generator.next() % 2 == 0 ? count : 0)
            expectAsTheStandardLibrary(Self.digits(count, &generator), exponent)
        }
    }

    @Test func randomNumbersOfAnySizeReadAsTheStandardLibraryReadsThem() {
        var generator = SplitMix64(seed: 0xDEC1_3A3)
        for _ in 0..<3_000 {
            let count = 1 + Int(generator.next() % 40)
            let exponent = Int(generator.next() % 760) - 400 - count
            expectAsTheStandardLibrary(Self.digits(count, &generator), exponent)
        }
        for count in [57, 100, 163, 300, 500, 766, 767, 768, 769, 770, 900] {
            for _ in 0..<20 {
                let exponent = Int(generator.next() % 760) - 400 - count
                expectAsTheStandardLibrary("1" + Self.digits(count - 1, &generator), exponent)
            }
        }
    }

    /// The shortest digits the standard library prints for a double read back as that double.
    @Test func randomDoublesReadBackFromTheirDescriptions() {
        var generator = SplitMix64(seed: 0xDEC1_3A4)
        for _ in 0..<20_000 {
            let value = Double(bitPattern: generator.next()).magnitude
            guard value.isFinite else {
                continue
            }
            let decimal = Self.decimal(value)
            #expect(nearest(decimal.digits, decimal.exponent)?.bitPattern == value.bitPattern, "\(value)")
        }
    }

    /// The digits and power of ten of a double's description, which is `d.ddd`, `d.ddde±x` or `de±x`.
    private static func decimal(_ value: Double) -> (digits: String, exponent: Int) {
        let parts = "\(value)".split(separator: "e", maxSplits: 1)
        let mantissa = parts.first.map(String.init) ?? "0"
        let written = parts.count > 1 ? Int(parts[1]) ?? 0 : 0
        let fraction = mantissa.split(separator: ".", omittingEmptySubsequences: false).dropFirst().first ?? ""
        return (mantissa.filter { $0 != "." }, written - fraction.count)
    }
}
