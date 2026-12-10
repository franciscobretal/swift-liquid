import Liquid
import LiquidTestSupport
import Testing

@Suite("String filters")
struct StringFilterTests {
    @Test func caseFilters() throws {
        #expect(try apply("upcase", "hello", []) == "HELLO")
        #expect(try apply("downcase", "HeLLo", []) == "hello")
        #expect(try apply("capitalize", "hELLO wORLD", []) == "Hello world")
        #expect(try apply("capitalize", "", []) == "")
        #expect(try apply("upcase", 5, []) == "5")
        #expect(try apply("upcase", .null, []) == "")
        #expect(try apply("downcase", .safe("<B>"), []) == .safe("<b>"))
    }

    @Test func caseFiltersMapUnicode() throws {
        #expect(try apply("upcase", "straße", []) == "STRASSE")
        #expect(try apply("downcase", "ÉCOLE", []) == "école")
        #expect(try apply("capitalize", "ǆemal", []) == "ǅemal")
        #expect(try apply("upcase", "日本", []) == "日本")
    }

    @Test func appendAndPrepend() throws {
        #expect(try apply("append", "hello", [" there"]) == "hello there")
        #expect(try apply("prepend", "hello", [5]) == "5hello")
        #expect(try apply("append", .null, ["hi"]) == "hi")
        #expect(try apply("append", "hi", [.null]) == "hi")
        #expect(try apply("append", ["a", 1], ["!"]) == #"["a", 1]!"#)
        #expect(try apply("append", 1.5, [true]) == "1.5true")
    }

    @Test func appendChecksArgumentCount() {
        #expect(failure("append", "hello", [])?.message == "wrong number of arguments (given 1, expected 2)")
        #expect(failure("append", "a", ["b", "c"])?.message == "wrong number of arguments (given 3, expected 2)")
        #expect(failure("append", "a", ["b"], keyword: ["x": 1])?.kind == .argument)
        #expect(failure("upcase", "a", [1])?.message == "wrong number of arguments (given 2, expected 1)")
    }

    @Test func stripFilters() throws {
        let padded: LiquidValue = " \t\r\n\0 hello \t\r\n "
        #expect(try apply("strip", padded, []) == "hello")
        #expect(try apply("lstrip", padded, []) == "hello \t\r\n ")
        #expect(try apply("rstrip", padded, []) == " \t\r\n\0 hello")
        #expect(try apply("strip", "\u{00A0}x\u{00A0}", []) == "\u{00A0}x\u{00A0}")
        #expect(try apply("strip", "   ", []) == "")
        #expect(try apply("strip", 5, []) == "5")
    }

    @Test func whitespaceFiltersKeepSafeTextSafe() throws {
        #expect(try apply("strip", .safe(" <b>x</b> "), []) == .safe("<b>x</b>"))
        #expect(try apply("lstrip", .safe(" <b>"), []) == .safe("<b>"))
        #expect(try apply("rstrip", .safe("<b> "), []) == .safe("<b>"))
        #expect(try apply("strip_newlines", .safe("<b>\n</b>"), []) == .string("<b></b>"))
        #expect(try apply("strip", " <b> ", []) == .string("<b>"))
    }

    @Test func stripNewlines() throws {
        #expect(try apply("strip_newlines", "a\r\nb\nc\rd", []) == "abc\rd")
        #expect(try apply("strip_newlines", "\n", []) == "")
        #expect(try apply("strip_newlines", .null, []) == "")
    }

    @Test func squish() throws {
        #expect(try apply("squish", " \n\t\r\nHello  \n\t World!  ", []) == "Hello World!")
        #expect(try apply("squish", "", []) == "")
        #expect(try apply("squish", .null, []) == .null)
        #expect(try apply("squish", 5.2, []) == "5.2")
        #expect(try apply("squish", "a\u{00A0} b", []) == "a\u{00A0} b")
    }

    @Test func textOfEveryValue() throws {
        #expect(try apply("append", true, [false]) == "truefalse")
        #expect(try apply("append", .range(LiquidRange(1, 3)), [""]) == "1..3")
        #expect(try apply("append", ["a": 1, "b": ["c", .null]], [""]) == #"{"a"=>1, "b"=>["c", nil]}"#)
        #expect(try apply("append", 1e20, [""]) == "1.0e+20")
        #expect(try apply("append", 0.0001, [""]) == "0.0001")
        #expect(try apply("append", 0.00001, [""]) == "1.0e-05")
        #expect(try apply("append", 1e15, [""]) == "1.0e+15")
        #expect(try apply("append", 1e14, [""]) == "100000000000000.0")
        #expect(try apply("append", 1e16, [""]) == "1.0e+16")
        #expect(try apply("append", -0.0, [""]) == "-0.0")
        #expect(try apply("append", .double(.nan), [""]) == "NaN")
        #expect(try apply("append", .double(-.infinity), [""]) == "-Infinity")
        #expect(try apply("append", 123.456, [""]) == "123.456")
    }

    @Test func textOfStringsInsideArraysIsInspected() throws {
        let tricky: LiquidValue = ["q\"\\\n\t\r\u{1}\u{7F}\u{1B}#{x}#$#@#é"]
        #expect(try apply("append", tricky, [""]) == ##"["q\"\\\n\t\r\u0001\u007F\e\#{x}\#$\#@#é"]"##)
        #expect(try apply("append", ["\u{0C}\u{0B}\u{08}\u{07}"], [""]) == #"["\f\v\b\a"]"#)
    }

    @Test func textOfDrops() throws {
        #expect(try apply("append", .drop(AnyLiquidDrop(Plain())), ["!"]) == "!")
        #expect(try apply("append", .drop(AnyLiquidDrop(Titled())), ["!"]) == "Title!")
        #expect(try apply("append", [.drop(AnyLiquidDrop(Plain()))], ["!"]) == "[nil]!")
    }

    @Test func caseMappingIsBoundedByTheLimit() {
        let context = FilterHarness.limited(10)
        #expect(failure("upcase", "ßßßßß", [], context: context) == nil)
        #expect(failure("upcase", "ßßßßßß", [], context: context)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("downcase", "ABCDEFGHIJK", [], context: context)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("capitalize", "abcdefghijk", [], context: context)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("capitalize", "ŉabcdefghi", [], context: context)?.kind == .limitExceeded(.assignBytes))
    }

    @Test func appendIsBoundedByTheLimit() {
        let context = FilterHarness.limited(10)
        #expect(failure("append", "12345", ["12345"], context: context) == nil)
        let breach = failure("append", "12345", ["123456"], context: context)
        #expect(breach?.kind == .limitExceeded(.assignBytes))
        #expect(breach?.message == "The value built by 'append' is larger than the limit of 10 bytes")
        #expect(failure("prepend", "12345", ["123456"], context: context)?.kind == .limitExceeded(.assignBytes))
        let nested: LiquidValue = [["0123456789"]]
        #expect(failure("append", nested, [""], context: context)?.kind == .limitExceeded(.assignBytes))
    }

    @Test func deeplyNestedValuesAreRefused() {
        var value: LiquidValue = "x"
        for _ in 0..<200 {
            value = [value]
        }
        #expect(failure("append", value, [""])?.message == "The value nests more than 64 levels")
        var object: LiquidValue = "x"
        for _ in 0..<200 {
            object = ["k": object]
        }
        #expect(failure("append", object, [""])?.kind == .render)
    }
}

private final class Plain: LiquidDrop {
    func value(for key: String) -> LiquidValue? { nil }
}

private final class Titled: LiquidDrop {
    func value(for key: String) -> LiquidValue? { key == "title" ? "Title" : nil }
    func toLiquid() -> LiquidValue? { "Title" }
}
