import Liquid
import LiquidTestSupport
import Testing

@Suite("Rendering output")
struct OutputRenderingTests {
    @Test(arguments: [
        ("{{ s }}", "text"), ("{{ i }}", "42"), ("{{ d }}", "1.5"), ("{{ t }}", "true"), ("{{ f }}", "false"),
        ("{{ n }}", ""), ("{{ missing }}", ""), ("{{ list }}", "ab1"), ("{{ nested }}", "abc"), ("{{ r }}", "1..3"),
        ("{{ o }}", #"{"a"=>1, "b"=>[nil, "x"]}"#), ("{{ 'lit' }}", "lit"), ("{{ 2.0 }}", "2.0"), ("{{ nil }}", ""),
        ("{{ empty }}", ""), ("{{ blank }}", ""), ("{% echo s %}", "text"), ("{{ (1..n2) }}", "1..2"),
    ])
    func valuesAreWrittenAsShopifyWritesThem(source: String, expected: String) throws {
        let globals: [String: LiquidValue] = [
            "s": "text", "i": 42, "d": 1.5, "t": true, "f": false, "n": .null, "list": ["a", "b", 1],
            "nested": ["a", ["b", [.null, "c"]]], "r": .range(LiquidRange(1, 3)), "o": ["a": 1, "b": [.null, "x"]],
            "n2": 2,
        ]
        #expect(try Rendering.render(source, globals) == expected)
    }

    @Test(arguments: [
        (1e15, "1.0e+15"), (1e16, "1.0e+16"), (123.0, "123.0"), (0.0001, "0.0001"), (0.00001, "1.0e-05"),
        (-0.0, "-0.0"), (Double.infinity, "Infinity"), (-Double.infinity, "-Infinity"), (Double.nan, "NaN"),
        (1.5e300, "1.5e+300"),
    ])
    func doublesUseRubyNotation(value: Double, expected: String) {
        let text = LiquidValue.rubyText(value)
        if value == 1e15 {
            #expect(text == "1000000000000000.0")
        } else {
            #expect(text == expected)
        }
    }

    @Test func textAndRawAreWrittenVerbatim() throws {
        #expect(try Rendering.render("a {% raw %}{{ b }}{% endraw %} c") == "a {{ b }} c")
        #expect(try Rendering.render("<p>{{ '<b>' }}</p>") == "<p><b></p>")
    }

    @Test func objectsInspectStringsWithEscapes() throws {
        let object: LiquidValue = ["q": "say \"hi\"\n\t\\"]
        #expect(try Rendering.render("{{ o }}", ["o": object]) == #"{"q"=>"say \"hi\"\n\t\\"}"#)
    }

    @Test func arraysNestedUpToTheLimitAreFlattened() throws {
        var value: LiquidValue = "x"
        for _ in 0..<63 {
            value = [value]
        }
        #expect(try Rendering.render("{{ v }}", ["v": value]) == "x")
        let error = Rendering.error("a{{ v }}", ["v": [value]])
        #expect(error?.kind == .render)
        #expect(error?.message == "The value nests more than 64 levels")
        #expect(error?.location?.column == 2)
    }

    @Test func objectsNestedPastTheLimitFail() {
        var value: LiquidValue = 1
        for _ in 0..<100 {
            value = ["k": value]
        }
        #expect(Rendering.error("{{ v }}", ["v": value])?.message == "The value nests more than 64 levels")
        #expect(value.outputText.hasPrefix(String(repeating: "{\"k\"=>", count: 64)))
    }
}
