import Liquid
import LiquidTestSupport
import Testing

@Suite("default")
struct DefaultFilterTests {
    @Test func replacesNilFalseAndEmptyValues() throws {
        for missing: LiquidValue in [.null, false, "", .safe(""), [], [:]] {
            #expect(try apply("default", missing, ["fallback"]) == "fallback")
        }
        for kept: LiquidValue in [0, 0.0, true, " ", ["a"], ["k": 1], .range(LiquidRange(2, 1))] {
            #expect(try apply("default", kept, ["fallback"]) == kept)
        }
        #expect(try apply("default", .null, []) == "")
    }

    @Test func allowFalseKeepsFalse() throws {
        #expect(try apply("default", false, ["bar"], keyword: ["allow_false": true]) == false)
        #expect(try apply("default", false, ["bar"], keyword: ["allow_false": false]) == "bar")
        #expect(try apply("default", .null, ["bar"], keyword: ["allow_false": true]) == "bar")
        #expect(try apply("default", "", ["bar"], keyword: ["allow_false": true]) == "bar")
        #expect(try apply("default", false, [], keyword: ["allow_false": true]) == ["allow_false": true])
    }

    @Test func argumentCount() {
        #expect(
            failure("default", .null, ["a", "b", "c"])?.message == "wrong number of arguments (given 4, expected 1..3)")
        #expect(failure("default", .null, ["a", "b"], keyword: ["allow_false": true])?.kind == .argument)
    }
}

extension DefaultFilterTests {
    @Test func dropsAreKept() throws {
        let drop = LiquidValue.drop(AnyLiquidDrop(Shelf()))
        #expect(try apply("default", drop, ["x"]) == drop)
    }
}
