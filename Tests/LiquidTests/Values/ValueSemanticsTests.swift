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

    @Test func inspectionIsDepthCapped() {
        var value: LiquidValue = ["x": 1]
        for _ in 0..<100 {
            value = ["a": value]
        }
        #expect(value.outputText.contains("..."))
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
        #expect(LiquidValue.double(2.9).strictInteger == 2)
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
