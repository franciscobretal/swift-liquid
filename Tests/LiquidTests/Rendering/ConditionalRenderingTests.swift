import Liquid
import LiquidTestSupport
import Testing

@Suite("Rendering if, unless and case")
struct ConditionalRenderingTests {
    @Test(arguments: [
        ("{% if a %}A{% elsif b %}B{% else %}C{% endif %}", "A"),
        ("{% if x %}A{% elsif b %}B{% else %}C{% endif %}", "B"),
        ("{% if x %}A{% elsif x %}B{% else %}C{% endif %}", "C"),
        ("{% if x %}A{% elsif x %}B{% endif %}", ""),
        ("{% unless a %}A{% else %}C{% endunless %}", "C"),
        ("{% unless x %}A{% else %}C{% endunless %}", "A"),
        ("{% unless a %}A{% elsif b %}B{% endunless %}", "B"),
        ("{% unless a %}A{% elsif x %}B{% endunless %}", ""),
    ])
    func branches(source: String, expected: String) throws {
        #expect(try Rendering.render(source, ["a": true, "b": 1]) == expected)
    }

    @Test(arguments: [
        ("{% case x %}{% when 1 %}one{% when 2 %}two{% else %}other{% endcase %}", 2, "two"),
        ("{% case x %}{% when 1 %}one{% when 2 %}two{% else %}other{% endcase %}", 3, "other"),
        ("{% case x %}{% when 1, 2 or 3 %}small{% endcase %}", 3, "small"),
        ("{% case x %}{% when 1 %}a{% when 1 %}b{% endcase %}", 1, "ab"),
        ("{% case x %}{% when 1, 1 %}a{% endcase %}", 1, "aa"),
        ("{% case x %}{% else %}e{% when 1 %}a{% else %}f{% endcase %}", 1, "ea"),
        ("{% case x %}{% when 1.0 %}a{% endcase %}", 1, "a"),
        ("{% case x %}{% when '1' %}a{% endcase %}", 1, ""),
        ("{% case x %}{% endcase %}", 1, ""),
    ])
    func caseRendersEveryMatchingWhen(source: String, subject: Int, expected: String) throws {
        #expect(try Rendering.render(source, ["x": .int(subject)]) == expected)
    }

    @Test func caseComparesWithEmptyAndBlank() throws {
        let source = "{% case x %}{% when empty %}empty{% when blank %}blank{% endcase %}"
        #expect(try Rendering.render(source, ["x": ""]) == "emptyblank")
        #expect(try Rendering.render(source, ["x": " "]) == "blank")
        #expect(try Rendering.render("{% case empty %}{% when x %}y{% endcase %}", ["x": []]) == "y")
    }

    @Test func comparisonErrorsInConditionsArePropagated() {
        #expect(Rendering.error("{% unless 1 > 'a' %}{% endunless %}")?.kind == .argument)
        #expect(Rendering.error("{% if false %}{% elsif 1 > 'a' %}{% endif %}")?.kind == .argument)
    }
}
