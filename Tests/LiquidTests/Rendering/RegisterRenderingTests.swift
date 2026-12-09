import Liquid
import LiquidTestSupport
import Testing

@Suite("Rendering cycle, increment, decrement and ifchanged")
struct RegisterRenderingTests {
    @Test(arguments: [
        ("{% cycle 'a', 'b' %}{% cycle 'a', 'b' %}{% cycle 'a', 'b' %}", "aba"),
        ("{% cycle 'a', 'b' %}{% cycle 'a', 'c' %}", "aa"),
        ("{% cycle 'g': 'a', 'b' %}{% cycle 'g': 'x', 'y', 'z' %}{% cycle 'g': 'x', 'y', 'z' %}", "ayz"),
        ("{% cycle 'g': 'a', 'b', 'c' %}{% cycle 'g': 'a', 'b', 'c' %}{% cycle 'g': 'x', 'y' %}", "ab"),
        ("{% cycle g: 'a', 'b' %}{% cycle h: 'a', 'b' %}", "ab"),
        ("{% cycle 1, list, nil %}{% cycle 1, list, nil %}{% cycle 1, list, nil %}{% cycle 1, list, nil %}", "1111"),
        ("{% for i in (1..4) %}{% cycle 1, list, nil %}{% endfor %}", "1xy1"),
        ("{% cycle 1, nil, 'x' %}{% cycle 1, nil, 'x' %}{% cycle 1, nil, 'x' %}", "1x"),
        ("{% cycle g: 'a', 'b' %}{% cycle '1': 'a', 'b' %}{% cycle 1: 'a', 'b' %}{% cycle 1: 'a', 'b' %}", "aaab"),
        ("{% for i in (1..4) %}{% cycle 'odd', 'even' %} {% endfor %}", "odd even odd even "),
    ])
    func cycle(source: String, expected: String) throws {
        #expect(try Rendering.render(source, ["list": ["x", "y"], "g": "same", "h": "same"]) == expected)
    }

    @Test(arguments: [
        ("{% increment a %}{% increment a %}{% increment b %}", "010"),
        ("{% decrement a %}{% decrement a %}{% increment a %}", "-1-2-2"),
        ("{% increment a %}{{ a }}", "01"),
        ("{% assign a = 5 %}{% increment a %}{% increment a %}{{ a }}", "015"),
        ("{% capture x %}{% increment a %}{% endcapture %}[{{ x }}]{% increment a %}", "[0]1"),
    ])
    func counters(source: String, expected: String) throws {
        #expect(try Rendering.render(source) == expected)
    }

    @Test func countersOverflowCleanly() {
        let error = Rendering.error("{% increment n %}{% increment n %}", ["n": .int(Int.max)])
        #expect(error?.kind == .render)
        #expect(error?.message == "The counter 'n' overflows")
        #expect(Rendering.error("{% decrement n %}", ["n": .int(Int.min)])?.kind == .render)
    }

    @Test func ifchangedWritesOnlyChanges() throws {
        let source = "{% for i in list %}{% ifchanged %}{{ i }}{% endifchanged %}{% endfor %}"
        #expect(try Rendering.render(source, ["list": [1, 1, 2, 2, 1]]) == "121")
        let breaking = "{% for i in (1..3) %}{% ifchanged %}{{ i }}{% break %}{% endifchanged %}{% endfor %}"
        #expect(try Rendering.render(breaking) == "1")
    }
}
