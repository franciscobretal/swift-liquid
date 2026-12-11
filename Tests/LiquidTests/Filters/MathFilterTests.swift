import Liquid
import LiquidTestSupport
import Testing

@Suite("Math filters")
struct MathFilterTests {
    @Test func integerArithmetic() throws {
        #expect(try apply("plus", 10, [2]) == 12)
        #expect(try apply("minus", 10, [12]) == -2)
        #expect(try apply("times", -5, [2]) == -10)
        #expect(try apply("divided_by", 9, [2]) == 4)
        #expect(try apply("divided_by", -7, [2]) == -4)
        #expect(try apply("divided_by", 7, [-2]) == -4)
        #expect(try apply("modulo", -7, [3]) == 2)
        #expect(try apply("modulo", 7, [-3]) == -2)
        #expect(try apply("modulo", .int(Int.min), [-1]) == 0)
    }

    /// A string of at most 128 bytes is read as a number, among them decimals the standard library's parser traps
    /// on.
    @Test func stringsThatTrapTheStandardLibraryAreReadAsNumbers() throws {
        let short = LiquidValue.string(TrappingDecimals.short)
        let value = LiquidValue.double(TrappingDecimals.shortValue)
        #expect(try apply("plus", short, [0]) == value)
        #expect(try apply("plus", 0, [short]) == value)
        #expect(try apply("abs", .string("-" + TrappingDecimals.short), []) == value)
        #expect(try apply("times", .string(" " + TrappingDecimals.short + " "), [1]) == value)
        #expect(try apply("at_most", short, [.string(TrappingDecimals.short)]) == value)
        // 127 bytes of the same shape, and the longest decimal a filter reads.
        let digits = "9" + String(repeating: "1", count: 111) + "." + String(repeating: "5", count: 14)
        #expect(digits.utf8.count == 127)
        #expect(try apply("plus", .string(digits), [0]) == .double(9.111111111111111e111))
        #expect(try apply("plus", .string("1." + String(repeating: "9", count: 126)), [0]) == 2.0)
    }

    @Test func floatArithmeticIsDecimal() throws {
        #expect(try apply("plus", 0.1, [0.2]) == 0.3)
        #expect(try apply("minus", 10.1, [2.2]) == 7.9)
        #expect(try apply("times", 0.1, [3]) == 0.3)
        #expect(try apply("modulo", 10.1, [7.0]) == 3.1)
        #expect(try apply("modulo", -1.5, [1]) == 0.5)
        #expect(try apply("plus", 10, [2.0]) == 12.0)
        #expect(try apply("divided_by", 20, [7.0]) == 2.857142857142857)
        #expect(try apply("divided_by", 0, [1.1]) == 0.0)
        #expect(try apply("divided_by", 0.3, [0.1]) == 3.0)
        #expect(try apply("divided_by", 0.7, [0.1]) == 7.0)
        #expect(try apply("divided_by", -0.3, [0.1]) == -3.0)
        #expect(try apply("divided_by", 0.3, [-0.1]) == -3.0)
        #expect(try apply("divided_by", "0.69", [0.23]) == 3.0)
        #expect(try apply("divided_by", 1.0, [3]) == .double(1.0 / 3))
        #expect(try apply("divided_by", 2.0, [3]) == .double(2.0 / 3))
        // Ruby's BigDecimal gives this; Double division gives 3.333333333333333e-07.
        #expect(try apply("divided_by", 0.000001, [3]) == 3.3333333333333335e-07)
        #expect(try apply("divided_by", 1e300, [7]) == .double(1e300 / 7))
        #expect(try apply("divided_by", 9e18, [7e18]) == .double(9e18 / 7e18))
        #expect(try apply("divided_by", 9e18, [0.000000000000000001]) == .double(9e18 / 1e-18))
        #expect(try apply("divided_by", 0.000000000000000001, [9.0e18]) == .double(1e-18 / 9e18))
        #expect(try apply("plus", 1e300, [1e300]) == 2e300)
        #expect(try apply("times", 1e-300, [1e-300]) == 0.0)
        #expect(try apply("modulo", 1e300, [7.5]) == 2.5)
        #expect(try apply("modulo", -1e300, [7.5]) == 5.0)
        #expect(try apply("modulo", 1e300, [-7.5]) == -5.0)
        #expect(try apply("modulo", -1e300, [-7.5]) == -2.5)
        #expect(try apply("modulo", 1e20, [7]) == 2.0)
        #expect(try apply("modulo", 0.3, [0.1]) == 0.0)
        #expect(try apply("modulo", 1e-300, [3]) == .double(1e-300))
        #expect(try apply("modulo", 5, [1e300]) == .double(5))
        #expect(try apply("modulo", .int(Int.min), [0.5]) == 0.0)
        #expect(try apply("modulo", 7, [.double(.infinity)]) == 7.0)
    }

    @Test func operandsAreReadAsShopifyReadsThem() throws {
        #expect(try apply("plus", "10.1", ["2.2"]) == 12.3)
        #expect(try apply("plus", "foo", ["2.0"]) == 2.0)
        #expect(try apply("plus", " 12px", [.null]) == 12)
        #expect(try apply("plus", "1_000", [1]) == 1001)
        #expect(try apply("plus", "-5", ["+5"]) == 0)
        #expect(try apply("plus", "1e5", [0]) == 1)
        #expect(try apply("plus", ["a"], [true]) == 0)
        #expect(try apply("plus", .safe("3"), [.drop(AnyLiquidDrop(Count()))]) == 10)
        #expect(failure("plus", "99999999999999999999", [1])?.message == "integer overflow")
    }

    /// A string is read no further than its first 128 bytes, so whether a longer one is a decimal is not known: it is
    /// read as its leading integer.
    @Test func aStringLongerThanTheNumericPrefixIsNeverADecimal() throws {
        let fraction = String(repeating: "5", count: 126)  // 128 bytes in all
        #expect(try apply("plus", .string("1." + fraction), [0]) == 1.5555555555555556)
        #expect(try apply("plus", .string("1." + fraction + "55"), [0]) == 1)
        #expect(try apply("plus", .string("1.5" + String(repeating: " ", count: 200)), [0]) == 1)
    }

    /// Shopify divides floats as `BigDecimal`s, whose division by zero gives an infinity or NaN rather than an error.
    @Test func dividingByZeroWithAFloatGivesAnInfinityOrNaN() throws {
        #expect(try apply("divided_by", 10.0, [0.0]) == .double(.infinity))
        #expect(try apply("divided_by", 10, [0.0]) == .double(.infinity))
        #expect(try apply("divided_by", -1.5, [0]) == .double(-.infinity))
        #expect(try apply("divided_by", "2.5", ["0"]) == .double(.infinity))
        let nan = try apply("divided_by", 0.0, [0])
        guard case .double(let value) = nan else {
            Issue.record("not a float: \(nan)")
            return
        }
        #expect(value.isNaN)
        #expect(try Rendering.render("{{ 10.0 | divided_by: 0.0 }}|{{ -1 | divided_by: 0.0 }}") == "Infinity|-Infinity")
        #expect(try Rendering.render("{{ 0.0 | divided_by: 0.0 }}") == "NaN")
        #expect(Rendering.error("{{ 10.0 | divided_by: 0.0 | round }}")?.message == "Computation results in 'Infinity'")
        #expect(failure("modulo", 10.0, [0.0])?.message == "divided by 0")
    }

    @Test func overflowAndDivisionByZeroAreErrors() {
        #expect(failure("plus", .int(Int.max), [1])?.message == "integer overflow")
        #expect(failure("minus", .int(Int.min), [1])?.kind == .render)
        #expect(failure("times", .int(Int.max), [2])?.kind == .render)
        #expect(failure("divided_by", .int(Int.min), [-1])?.message == "integer overflow")
        #expect(failure("divided_by", 10, [0])?.message == "divided by 0")
        #expect(failure("divided_by", 10, [.null])?.message == "divided by 0")
        #expect(failure("modulo", 10, [0])?.message == "divided by 0")
        #expect(failure("modulo", 1.5, ["foo"])?.message == "divided by 0")
        #expect(failure("abs", .int(Int.min), [])?.message == "integer overflow")
        #expect(failure("plus", 1, [])?.message == "wrong number of arguments (given 1, expected 2)")
        #expect(failure("times", 1, [1, 2])?.kind == .argument)
    }

    @Test func abs() throws {
        #expect(try apply("abs", -5, []) == 5)
        #expect(try apply("abs", -5.4, []) == 5.4)
        #expect(try apply("abs", "-5.1", []) == 5.1)
        #expect(try apply("abs", "hello", []) == 0)
        #expect(failure("abs", -3, [1])?.kind == .argument)
    }

    @Test func round() throws {
        #expect(try apply("round", 5.6, []) == 6)
        #expect(try apply("round", 2.5, []) == 3)
        #expect(try apply("round", -2.5, []) == -3)
        #expect(try apply("round", 1.125, [2]) == 1.13)
        #expect(try apply("round", 2.675, [2]) == 2.68)
        #expect(try apply("round", "5.666666", [2]) == 5.67)
        #expect(try apply("round", 5.666, [1.2]) == 5.7)
        #expect(try apply("round", 5.666, [-2]) == 0)
        #expect(try apply("round", 1234.5, [-2]) == 1200)
        #expect(try apply("round", 5.666, ["foo"]) == 6)
        #expect(try apply("round", 5, [2]) == 5)
        #expect(try apply("round", 15, [-1]) == 20)
        #expect(try apply("round", -15, [-1]) == -20)
        #expect(try apply("round", 1234, [-30]) == 0)
        #expect(try apply("round", 5.5, [20]) == 5.5)
        #expect(try apply("round", 1e300, [2]) == 1e300)
        #expect(failure("round", 1e300, [-2])?.message == "integer overflow")
        #expect(try apply("round", 1e20, [2]) == 1e20)
        #expect(try apply("times", .double(.infinity), [2]) == .double(.infinity))
        #expect(try apply("round", 1e-20, [2]) == 0.0)
        #expect(try apply("round", 1.5e-19, [19]) == 2e-19)
        #expect(try apply("round", .double(.infinity), [2]) == .double(.infinity))
    }

    @Test func roundFailures() {
        #expect(failure("round", .double(.nan), [])?.message == "Computation results in 'NaN' (Not a Number)")
        #expect(failure("round", .double(.infinity), [])?.message == "Computation results in 'Infinity'")
        #expect(failure("round", 1e300, [])?.message == "integer overflow")
        #expect(failure("round", .int(Int.max), [-1])?.message == "integer overflow")
        #expect(failure("round", .int(Int.max), [-19])?.message == "integer overflow")
        #expect(failure("round", 5, [1, 2])?.kind == .argument)
    }

    @Test func ceilAndFloor() throws {
        #expect(try apply("ceil", 5.4, []) == 6)
        #expect(try apply("ceil", -5.4, []) == -5)
        #expect(try apply("floor", -5.4, []) == -6)
        #expect(try apply("floor", "5.1", []) == 5)
        #expect(try apply("floor", 5, []) == 5)
        #expect(failure("ceil", .double(-.infinity), [])?.message == "Computation results in '-Infinity'")
        #expect(failure("floor", 1e300, [])?.message == "integer overflow")
        #expect(failure("ceil", 1, [1])?.kind == .argument)
    }

    @Test func atLeastAndAtMost() throws {
        #expect(try apply("at_least", 5, [8]) == 8)
        #expect(try apply("at_least", 8.4, [5.9]) == 8.4)
        #expect(try apply("at_least", "abc", [-2]) == 0)
        #expect(try apply("at_most", 5.4, [8.9]) == 5.4)
        #expect(try apply("at_most", "9", [8]) == 8)
        #expect(try apply("at_most", 5, [.null]) == 0)
        #expect(try apply("at_least", .int(Int.max), [9.3e18]) == 9.3e18)
        #expect(try apply("at_least", 1, [.double(.nan)]) == 1)
        #expect(failure("at_least", 1, [])?.kind == .argument)
        #expect(failure("at_most", 1, [1, 2])?.kind == .argument)
    }
}

private final class Count: LiquidDrop {
    func value(for key: String) -> LiquidValue? { nil }
    func toLiquid() -> LiquidValue? { 7 }
}
