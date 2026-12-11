import LiquidTestSupport
import Testing

@testable import Liquid

/// A float's shortest digits are read from the standard library's description a byte at a time, and an exact
/// decimal becomes a double by one division when both of its parts are doubles exactly. Both must give what the
/// plain reading gives: splitting the description as text, and reading the decimal's digits as a double.
@Suite("Shortest digits")
struct ShortestDigitsTests {
    /// The plain reading: the description split at `e` and `.`, with the zeros at both ends dropped.
    private static func reference(_ magnitude: Double) -> (digits: String, exponent: Int) {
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

    private static let edges: [Double] = [
        0, 0.5, 1, 1.5, 10, 100, 12_500, 0.125, 0.1, 0.2, 0.30000000000000004, 0.001, 0.0001, 0.00001, 1e-7, 1.5e-7,
        123.456, 1e15, 1e16, 1e17, 9_007_199_254_740_992, 9_007_199_254_740_994, 1.7976931348623157e308,
        .leastNonzeroMagnitude,
        2.2250738585072014e-308, 1e22, 1e23, 123_456_789_012_345_680, 0.1 + 0.7, 1.0 / 3.0, 2.0 / 3.0, 1e100, 1e-100,
        4.35, 19.99, 1_000_000, 99.99999999999999,
    ]

    /// The seed of the random samples, fixed so that a failure is the same on every run.
    private static let seed: UInt64 = 0xD161_75

    private static func samples() -> [Double] {
        var generator = SplitMix64(seed: seed)
        var values = edges
        for _ in 0..<20_000 {
            let bits = generator.next() as UInt64
            let double = Double(bitPattern: bits).magnitude
            if double.isFinite {
                values.append(double)
            }
            // Prices and the like: a few digits either side of the point.
            values.append(Double(bits % 10_000_000) / 100)
            values.append(Double(bits % 1_000_003) / 1_000)
        }
        return values
    }

    @Test func theDigitsAreThoseOfThePlainReading() {
        for magnitude in Self.samples() {
            let shortest = ShortestDigits(magnitude)
            let expected = Self.reference(magnitude)
            guard shortest.text == expected.digits, shortest.exponent == expected.exponent,
                shortest.count == expected.digits.utf8.count
            else {
                Issue.record("\(magnitude): \(shortest) is not \(expected)")
                return
            }
        }
    }

    @Test(arguments: [
        (0.0, 0, 1, 1), (0.5, 5, 1, 0), (12_500.0, 125, 3, 5), (0.125, 125, 3, 0), (0.001, 1, 1, -2), (1e-7, 1, 1, -6),
        (1.5e-7, 15, 2, -6), (1e22, 1, 1, 23), (123.456, 123_456, 6, 3),
        (Double.leastNonzeroMagnitude, 5, 1, -323),
    ])
    func knownDigits(magnitude: Double, value: Int, count: Int, exponent: Int) {
        let shortest = ShortestDigits(magnitude)
        #expect(shortest.value == value)
        #expect(shortest.count == count)
        #expect(shortest.exponent == exponent)
    }

    /// No double is described with more digits than an `Int` holds; text that had more keeps its leading digits
    /// and the place of its point.
    @Test(arguments: [
        ("9223372036854775807", 9_223_372_036_854_775_807, 19, 19),
        ("92233720368547758079", 9_223_372_036_854_775_807, 19, 20),
        ("92233720368547758090", 92_233_720_368_547_758, 17, 20),
        ("9223372036854775808.25e3", 92_233_720_368_547_758, 17, 22),
        ("0.00123456789012345678901234567890", 1_234_567_890_123_456_789, 19, -2),
    ])
    func digitsPastAnIntAreLeftOut(description: String, value: Int, count: Int, exponent: Int) {
        let shortest = ShortestDigits(reading: description)
        #expect(shortest.value == value)
        #expect(shortest.count == count)
        #expect(shortest.exponent == exponent)
    }

    @Test func aFloatIsWrittenAsRubyWritesIt() {
        let expected: [(Double, String)] = [
            (0, "0.0"), (-0.0, "-0.0"), (1, "1.0"), (-1.5, "-1.5"), (100, "100.0"), (12_500, "12500.0"),
            (0.125, "0.125"), (0.0001, "0.0001"), (0.00001, "1.0e-05"), (1.5e-7, "1.5e-07"),
            (123_456_789_012_345.6, "123456789012345.6"), (1e15, "1.0e+15"), (1e16, "1.0e+16"),
            (999_999_999_999_999, "999999999999999.0"), (1.7976931348623157e308, "1.7976931348623157e+308"),
            (.leastNonzeroMagnitude, "5.0e-324"), (1e100, "1.0e+100"), (.infinity, "Infinity"),
            (-.infinity, "-Infinity"), (19.99, "19.99"), (0.30000000000000004, "0.30000000000000004"),
        ]
        for (number, text) in expected {
            #expect(RubyFloat.text(number) == text)
        }
        #expect(RubyFloat.text(.nan) == "NaN")
    }

    /// The division is taken only when it rounds once; it must then agree with reading the digits, bit for bit.
    @Test func anExactDecimalBecomesTheDoubleItsDigitsReadAs() {
        var generator = SplitMix64(seed: Self.seed + 1)
        var decimals = [
            DecimalNumber(significand: 0, scale: 0), DecimalNumber(significand: 1, scale: 22),
            DecimalNumber(significand: 1, scale: 23), DecimalNumber(significand: 1 << 53, scale: 5),
            DecimalNumber(significand: (1 << 53) + 1, scale: 5), DecimalNumber(significand: -(1 << 53), scale: 22),
            DecimalNumber(significand: .max, scale: 18), DecimalNumber(significand: .min, scale: 37),
            DecimalNumber(significand: 1999, scale: 2), DecimalNumber(significand: 3, scale: 1),
        ]
        for _ in 0..<20_000 {
            let bits = generator.next() as UInt64
            let wide = Int(truncatingIfNeeded: bits)
            decimals.append(DecimalNumber(significand: wide >> Int(bits % 60), scale: Int(bits % 40)))
            decimals.append(DecimalNumber(significand: Int(bits % 100_000_000) - 50_000_000, scale: Int(bits % 7)))
        }
        for decimal in decimals {
            let read = Double("\(decimal.significand)e-\(decimal.scale)") ?? .nan
            guard decimal.double.bitPattern == read.bitPattern else {
                Issue.record("\(decimal) is \(decimal.double), and its digits read as \(read)")
                return
            }
        }
    }
}
