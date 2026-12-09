import Liquid
import Testing

@Suite("Value semantics used by rendering")
struct ValueSemanticsTests {
    @Test(arguments: [
        (LiquidValue.null, ""), (.bool(true), "true"), (.int(-3), "-3"), (.double(1.0), "1.0"),
        (.double(1e16), "1.0e+16"), (.double(1.5e-5), "1.5e-05"), (.double(.infinity), "Infinity"),
        (.double(-.infinity), "-Infinity"), (.double(.nan), "NaN"), (.range(LiquidRange(1, 3)), "1..3"),
        (.array(["a", .array(["b", .null, 2])]), "ab2"), (.object(["k": "v", "n": [1]]), #"{"k"=>"v", "n"=>[1]}"#),
        (.safe("<b>"), "<b>"),
    ])
    func outputText(value: LiquidValue, expected: String) {
        #expect(value.outputText == expected)
    }

    @Test func inspectionFailsPastTheDepthLimit() {
        var value: LiquidValue = ["x": 1]
        for _ in 0..<100 {
            value = ["a": value]
        }
        #expect(!value.outputText.contains("..."))
        #expect(throws: ValueTraversalFailure.self) { try value.forEachOutputPiece { _, _ in } }
        let mixed: LiquidValue = ["s": "q\"", "f": 2.5, "z": .null]
        #expect(mixed.outputText == #"{"s"=>"q\"", "f"=>2.5, "z"=>nil}"#)
    }

    @Test func equality() {
        let cases: [(LiquidValue, LiquidValue, Bool)] = [
            (.int(1), .double(1.0), true), ("a", .safe("a"), true), ([1, 2], [1.0, 2], true),
            (["a": 1], ["a": 1.0], true), ("1", 1, false), (.null, false, false), (.null, .null, true),
            (.range(LiquidRange(1, 2)), .range(LiquidRange(1, 2)), true),
        ]
        for (lhs, rhs, expected) in cases {
            #expect(lhs.liquidEquals(rhs) == expected, "\(lhs) == \(rhs)")
            #expect(rhs.liquidEquals(lhs) == expected, "\(rhs) == \(lhs)")
        }
    }

    @Test func emptyAndBlank() {
        #expect(LiquidValue.string("").isLiquidEmpty)
        #expect(LiquidValue.array([]).isLiquidEmpty)
        #expect(!LiquidValue.null.isLiquidEmpty)
        #expect(LiquidValue.string(" \n\t").isLiquidBlank)
        #expect(LiquidValue.null.isLiquidBlank)
        #expect(LiquidValue.bool(false).isLiquidBlank)
        #expect(!LiquidValue.int(0).isLiquidBlank)
    }

    @Test func containsAndOrdering() throws {
        #expect(LiquidValue.string("abcabd").liquidContains("abd"))
        #expect(!LiquidValue.string("abcab").liquidContains("abd"))
        #expect(LiquidValue.string("a1").liquidContains(1))
        #expect(LiquidValue.array([1, "x"]).liquidContains(1.0))
        #expect(LiquidValue.range(LiquidRange(1, 5)).liquidContains(3))
        #expect(!LiquidValue.int(1).liquidContains(1))
        #expect(LiquidValue.string("aaaaab").liquidContains("aaab"))
        #expect(LiquidValue.string("x").liquidContains(""))
        #expect(!LiquidValue.string("ab").liquidContains("abc"))
        #expect(try LiquidValue.int(1).liquidOrder(comparedTo: 1.5) == .ascending)
        #expect(try LiquidValue.string("b").liquidOrder(comparedTo: "a") == .descending)
        #expect(try LiquidValue.null.liquidOrder(comparedTo: 1) == nil)
        #expect(throws: ComparisonFailure.self) { try LiquidValue.int(1).liquidOrder(comparedTo: "1") }
    }

    @Test func integersAndCosts() {
        #expect(LiquidValue.double(2.9).strictInteger == nil)
        #expect(LiquidValue.double(2.0).strictInteger == nil)
        #expect(LiquidValue.string("0x10").strictInteger == 16)
        #expect(LiquidValue.string("1_000").strictInteger == 1_000)
        #expect(LiquidValue.string("010").strictInteger == 8)
        #expect(LiquidValue.string("-0b11").strictInteger == -3)
        #expect(LiquidValue.string("0o17").strictInteger == 15)
        #expect(LiquidValue.string("0d19").strictInteger == 19)
        #expect(LiquidValue.string("08").strictInteger == nil)
        #expect(LiquidValue.string("1__0").strictInteger == nil)
        #expect(LiquidValue.string("_1").strictInteger == nil)
        #expect(LiquidValue.string("99999999999999999999").strictInteger == nil)
        #expect(LiquidValue.string("-9223372036854775807").strictInteger == -Int.max)
        #expect(LiquidValue.double(2.9).truncatedInteger == 2)
        #expect(LiquidValue.double(-2.9).truncatedInteger == -2)
        #expect(LiquidValue.double(.infinity).truncatedInteger == nil)
        #expect(LiquidValue.string("12px").truncatedInteger == 12)
        #expect(LiquidValue.null.truncatedInteger == 0)
        #expect(LiquidValue.bool(true).truncatedInteger == nil)
        #expect(LiquidValue.string("1_2_3x").rangeBound == 123)
        #expect(LiquidValue.string("1__2").rangeBound == 1)
        #expect(LiquidValue.string("-9223372036854775808").rangeBound == Int.min)
        #expect(LiquidValue.string("9223372036854775808").rangeBound == nil)
        #expect(LiquidValue.string("12").strictInteger == 12)
        #expect(LiquidValue.string("1x").strictInteger == nil)
        #expect(LiquidValue.double(.nan).strictInteger == nil)
        #expect(LiquidValue.double(1e300).strictInteger == nil)
        #expect(LiquidValue.null.rangeBound == 0)
        #expect(LiquidValue.string(" 42abc").rangeBound == 42)
        #expect(LiquidValue.string("abc").rangeBound == 0)
        #expect(LiquidValue.double(1.5).rangeBound == nil)
        #expect(LiquidValue.string("héllo").assignCost == 6)
        #expect(LiquidValue.array([1, 2]).assignCost == 2 * MemoryLayout<LiquidValue>.stride)
        #expect(LiquidValue.bool(true).assignCost == 0)
    }
}

/// A drop whose plain value holds the drop itself, twice: walking it naively never ends.
private final class CyclicDrop: LiquidDrop, @unchecked Sendable {
    var shape = 0

    func value(for key: String) -> LiquidValue? { nil }

    func toLiquid() -> LiquidValue? {
        let me = LiquidValue.drop(AnyLiquidDrop(self))
        switch shape {
        case 0: return .object(["parent": me, "child": me])
        case 1: return .array([me, me])
        default: return me
        }
    }
}

@Suite("Value semantics on values that contain themselves")
struct CyclicValueTests {
    private func drop(_ shape: Int) -> LiquidValue {
        let drop = CyclicDrop()
        drop.shape = shape
        return .drop(AnyLiquidDrop(drop))
    }

    @Test(arguments: 0..<3)
    func walksEnd(shape: Int) {
        let value = drop(shape)
        _ = value.outputText
        #expect(value.liquidEquals(drop(shape)) == (shape == 2))
        #expect(!value.liquidContains("x"))
        #expect(value.lookup("parent", commands: false)?.lookup("missing") == nil)
        #expect(value.lookup("anything") == nil)
    }

    @Test func budgetsRunOutInsteadOfLooping() {
        var budget = 1_000
        #expect(!drop(0).liquidEquals(drop(0), budget: &budget))
        let wide: LiquidValue = .array((0..<2_000).map { .int($0) })
        var spent = 1_000
        #expect(!wide.liquidEquals(wide, budget: &spent))
        #expect(spent < 0)
        var other = 1_000
        #expect(!LiquidValue.string("abc").liquidContains(drop(0), budget: &other))
        #expect(other < 0)
    }
}

@Suite("Ruby number semantics")
struct RubyNumberTests {
    @Test(arguments: [
        (9_999_999_999_999_998.0, "9999999999999998.0"), (1e16, "1.0e+16"),
        (123_456_789_012_345.6, "123456789012345.6"),
        (0.0001, "0.0001"), (0.00001, "1.0e-05"), (-0.0, "-0.0"), (100.0, "100.0"), (2.5, "2.5"),
    ])
    func floatsPrintAsRubyDoes(value: Double, expected: String) {
        #expect(LiquidValue.double(value).outputText == expected)
    }

    @Test func integersAndDoublesCompareExactly() throws {
        #expect(!LiquidValue.int(9_007_199_254_740_993).liquidEquals(.double(9_007_199_254_740_992.0)))
        #expect(
            try LiquidValue.int(9_007_199_254_740_993).liquidOrder(comparedTo: .double(9_007_199_254_740_992.0))
                == .descending)
        #expect(
            LiquidValue.range(LiquidRange(1, 9_007_199_254_740_993)).liquidContains(.double(9_007_199_254_740_992.0)))
        #expect(!LiquidValue.range(LiquidRange(1, 3)).liquidContains(.double(3.5)))
    }

    @Test func comparisonErrorsNameRubyClasses() {
        let float = thrownMessage { try LiquidValue.double(1.5).liquidOrder(comparedTo: "a") }
        #expect(float == "comparison of Float with String failed")
        let integer = thrownMessage { try LiquidValue.int(1).liquidOrder(comparedTo: "a") }
        #expect(integer == "comparison of Integer with String failed")
        let string = thrownMessage { try LiquidValue.string("a").liquidOrder(comparedTo: 1.5) }
        #expect(string == "comparison of String with 1.5 failed")
    }

    private func thrownMessage(_ body: () throws -> LiquidValue.Order?) -> String? {
        do {
            _ = try body()
            return nil
        } catch let failure as ComparisonFailure {
            return failure.message
        } catch {
            return nil
        }
    }

    @Test func inspectionEscapesAsRubyDoes() {
        let text: LiquidValue = ["k": "\r\u{1B}\u{0C}\u{0B}\u{08}\u{07}\u{7F}\u{01}#{x}#$y#@z#"]
        #expect(text.outputText == ##"{"k"=>"\r\e\f\v\b\a\x7F\u0001\#{x}\#$y\#@z#"}"##)
    }
}
