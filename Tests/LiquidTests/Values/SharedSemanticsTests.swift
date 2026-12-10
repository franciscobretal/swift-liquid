import Liquid
import LiquidTestSupport
import Testing

/// The value semantics the renderer and the standard filters share, at the edges where Ruby's behaviour is easy to
/// get wrong.
@Suite("Shared value semantics")
struct SharedSemanticsTests {
    @Test func floatsArePlainUpToRubysExponent() {
        #expect(LiquidValue.double(999_999_999_999_999).outputText == "999999999999999.0")
        #expect(LiquidValue.double(1e15).outputText == "1.0e+15")
        #expect(LiquidValue.double(9.999999999999998e15).outputText == "9.999999999999998e+15")
        #expect(LiquidValue.double(9_007_199_254_740_994).outputText == "9.007199254740994e+15")
        #expect(LiquidValue.double(1e16).outputText == "1.0e+16")
        #expect(LiquidValue.double(0.0001).outputText == "0.0001")
        #expect(LiquidValue.double(0.00001).outputText == "1.0e-05")
        #expect(LiquidValue.double(-0.0).outputText == "-0.0")
        #expect(LiquidValue.double(.leastNonzeroMagnitude).outputText == "5.0e-324")
    }

    @Test func integersAndFloatsCompareExactly() throws {
        let big = LiquidValue.int(9_007_199_254_740_993)
        let near = LiquidValue.double(9_007_199_254_740_992)
        #expect(try !big.liquidEquals(near))
        #expect(try LiquidValue.int(Int.max).liquidEquals(.double(9.223372036854775807e18)) == false)
        #expect(try LiquidValue.int(3).liquidEquals(.double(3)))
        #expect(try !LiquidValue.double(.nan).liquidEquals(.double(.nan)))
        #expect(try big.liquidOrder(comparedTo: near) == .descending)
        #expect(try near.liquidOrder(comparedTo: big) == .ascending)
        #expect(try LiquidValue.int(-1).liquidOrder(comparedTo: .double(-0.5)) == .ascending)
        #expect(try LiquidValue.int(1).liquidOrder(comparedTo: .double(1e300)) == .ascending)
        #expect(try LiquidValue.int(1).liquidOrder(comparedTo: .double(-1e300)) == .descending)
        #expect(try LiquidValue.double(.nan).liquidOrder(comparedTo: 1) == nil)
    }

    @Test func comparingAFloatWithAStringNamesTheFloat() throws {
        let error = try #require(Rendering.error("{% if 1.5 < 'a' %}{% endif %}"))
        #expect(error.message == "comparison of Float with String failed")
        #expect(Rendering.error("{% if 1 < 'a' %}{% endif %}")?.message == "comparison of Integer with String failed")
    }

    @Test func deeplyNestedValuesCannotBeCompared() throws {
        var left: LiquidValue = 1
        var right: LiquidValue = 1
        for _ in 0..<100 {
            left = [left]
            right = ["k": right]
        }
        #expect(throws: ValueTraversalFailure.tooDeep) { try left.liquidEquals(left) }
        #expect(throws: ValueTraversalFailure.tooDeep) { try right.liquidEquals(right) }
        #expect(try LiquidValue.array([[1]]).liquidEquals([[1.0]]))
        #expect(failure("sort", [right, right], [])?.message == "The value nests more than 64 levels")
        #expect(failure("find_index", [["k": left]], ["k", left])?.kind == .render)
    }

    @Test func inspectionEscapesAsRuby() {
        let value: LiquidValue = ["k": "a\r\u{1B}\u{1}\u{7F}#{x}#$#@##"]
        #expect(value.outputText == ##"{"k"=>"a\r\e\u0001\u007F\#{x}\#$\#@##"}"##)
        let long = LiquidValue.object(["k": .string(String(repeating: "\"", count: 5000))])
        #expect(long.outputText.utf8.count == 10_000 + 9)
    }

    @Test func loopArgumentsReadRubyIntegers() throws {
        #expect(try Rendering.render("{% for i in (1..9) limit: '0x2' %}{{ i }}{% endfor %}") == "12")
        #expect(try Rendering.render("{% for i in (1..9) limit: ' 1_0 ' offset: '010' %}{{ i }}{% endfor %}") == "9")
        #expect(Rendering.error("{% for i in (1..3) limit: '99999999999999999999' %}{% endfor %}")?.kind == .argument)
        #expect(Rendering.error("{% for i in (1..3) limit: '1__0' %}{% endfor %}")?.message == "invalid integer")
    }

    /// An integer argument is read from its first 128 bytes: invalid text there is Ruby's error, and what follows is
    /// not read, where Ruby's `Integer()` would reject `x`.
    @Test func integerArgumentsAreReadFromTheirFirst128Bytes() throws {
        let padding = String(repeating: " ", count: 200)
        let template = "{% for i in (1..9) limit: n %}{{ i }}{% endfor %}"
        #expect(try Rendering.render(template, ["n": .string("2" + padding + "x")]) == "12")
        #expect(Rendering.error(template, ["n": .string("2x" + padding)])?.message == "invalid integer")
    }

    @Test func containsSearchesBytes() throws {
        #expect(
            try Rendering.render("{% if 'aaab' contains 'aab' %}T{% endif %}{% if 'é' contains '' %}E{% endif %}")
                == "TE")
    }
}
