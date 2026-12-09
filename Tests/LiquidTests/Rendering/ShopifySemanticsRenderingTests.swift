import Liquid
import LiquidTestSupport
import Testing

/// Behaviours where Shopify's Ruby implementation is easy to get subtly wrong.
@Suite("Rendering as Shopify does")
struct ShopifySemanticsRenderingTests {
    @Test func caseComparesEachWhenAfterTheBodiesBeforeIt() throws {
        let source = "{% case x %}{% when 1 %}one{% assign x = 2 %}{% when 2 %}two{% else %}else{% endcase %}"
        #expect(try Rendering.render(source, ["x": 1]) == "onetwo")
        let values = "{% case x %}{% when 1, 2 %}{% assign x = 2 %}hit{% endcase %}"
        #expect(try Rendering.render(values, ["x": 1]) == "hithit")
    }

    @Test func includeTakesACapturedName() throws {
        let environment = Rendering.environment(escaping: .html, partials: ["header": "<h1>"])
        let source = "{% capture n %}header{% endcapture %}{% include n %}"
        #expect(try Rendering.render(source, in: environment) == "<h1>")
    }

    @Test func strictModeAnswersAnIndexPastTheEndWithNil() throws {
        let environment = Rendering.environment(undefined: .strict)
        #expect(try Rendering.render("[{{ list[5] }}{{ list[-9] }}]", ["list": [1, 2]], in: environment) == "[]")
        let deeper = Rendering.error("{{ list[5].x }}", ["list": [1, 2]], in: environment)
        #expect(deeper?.kind == .undefinedVariable)
        #expect(Rendering.error("{{ list.missing }}", ["list": [1]], in: environment)?.kind == .undefinedVariable)
    }

    @Test(arguments: [
        ("{% if 'abc' contains empty %}T{% else %}F{% endif %}", "T"),
        ("{% if '' contains blank %}T{% else %}F{% endif %}", "T"),
        ("{% if list contains empty %}T{% else %}F{% endif %}", "F"),
        ("{% if nothing contains empty %}T{% else %}F{% endif %}", "F"),
        ("{% if empty contains 'a' %}T{% else %}F{% endif %}", "F"),
        ("{% if 'a, b' contains list %}T{% else %}F{% endif %}", "F"),
        ("{% if '[\"a\", \"b\"]' contains list %}T{% else %}F{% endif %}", "T"),
    ])
    func containsReadsItsRightSideAsRubysToS(source: String, expected: String) throws {
        #expect(try Rendering.render(source, ["list": ["a", "b"]]) == expected)
    }

    @Test func errorsPointAtWhatRaisedThem() throws {
        let loops = Rendering.environment(limits: LiquidLimits(maxLoopIterations: 3))
        let loop = try #require(Rendering.error("{% for i in (1..5) %}\n  {{ i }}{% endfor %}", in: loops))
        #expect(loop.location?.line == 1)
        #expect(loop.location?.column == 1)
        let output = Rendering.environment(limits: LiquidLimits(maxOutputBytes: 3))
        let text = try #require(Rendering.error("{% if true %}ab{% endif %}\ncd", in: output))
        #expect(text.location?.line == 1)
        #expect(text.location?.column == 27)
        let table = try #require(Rendering.error("{% tablerow i in (1..1) %}{% endtablerow %}", in: output))
        #expect(table.location?.column == 1)
        let scores = Rendering.environment(limits: LiquidLimits(maxRenderScore: 2))
        let score = try #require(Rendering.error("{% if true %}{% endif %}{% if true %}a{% endif %}", in: scores))
        #expect(score.location?.column == 38)
    }

    @Test func comparisonErrorsNameRubysClasses() {
        #expect(Rendering.error("{% if 1.5 < 'a' %}{% endif %}")?.message == "comparison of Float with String failed")
        #expect(Rendering.error("{% if 1 < 'a' %}{% endif %}")?.message == "comparison of Integer with String failed")
    }

    @Test func renderArgumentsNamedForloopWin() throws {
        let environment = Rendering.environment(partials: ["p": "{{ forloop }}"])
        #expect(
            try Rendering.render("{% render 'p' for list, forloop: 'mine' %}", ["list": [1, 2]], in: environment)
                == "minemine")
        #expect(
            try Rendering.render("{% render 'p' for list %}", ["list": [1]], in: environment) == "Liquid::ForloopDrop")
    }
}
