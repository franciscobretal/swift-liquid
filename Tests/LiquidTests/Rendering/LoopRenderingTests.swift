import Liquid
import LiquidTestSupport
import Testing

@Suite("Rendering for")
struct LoopRenderingTests {
    private let globals: [String: LiquidValue] = [
        "list": [1, 2, 3, 4, 5], "object": ["a": 1, "b": 2], "text": "abc", "none": .null, "big": .int(Int.max),
        "huge": .range(LiquidRange(0, Int.max)), "tags": ["x", "y"],
    ]

    @Test(arguments: [
        ("{% for i in list %}{{ i }}{% endfor %}", "12345"),
        ("{% for i in list reversed %}{{ i }}{% endfor %}", "54321"),
        ("{% for i in list limit: 2 %}{{ i }}{% endfor %}", "12"),
        ("{% for i in list offset: 3 %}{{ i }}{% endfor %}", "45"),
        ("{% for i in list reversed limit: 2 offset: 1 %}{{ i }}{% endfor %}", "32"),
        ("{% for i in list offset: -2 limit: 3 %}{{ i }}{% endfor %}", "1"),
        ("{% for i in list limit: -1 %}{{ i }}{% else %}none{% endfor %}", "none"),
        ("{% for i in list limit: nil offset: nil %}{{ i }}{% endfor %}", "12345"),
        ("{% for i in list limit: '2' %}{{ i }}{% endfor %}", "12"),
        ("{% for i in list limit: '0x2' %}{{ i }}{% endfor %}", "12"),
        ("{% for i in list limit: ' 1_0 ' offset: '03' %}{{ i }}{% endfor %}", "45"),
        ("{% for pair in object offset: 1 limit: 1 %}{{ pair[0] }}{% endfor %}", "b"),
        ("{% for pair in object reversed %}{{ pair[0] }}{% endfor %}", "ba"),
        ("{% for i in (3..6) %}{{ i }}{% endfor %}", "3456"),
        ("{% for i in (3..6) reversed offset: 1 %}{{ i }}{% endfor %}", "654"),
        ("{% for i in (6..3) %}{{ i }}{% else %}empty{% endfor %}", "empty"),
        ("{% for pair in object %}{{ pair[0] }}={{ pair[1] }};{% endfor %}", "a=1;b=2;"),
        ("{% for c in text %}[{{ c }}]{% endfor %}", "[abc]"),
        ("{% for c in text offset: 5 %}[{{ c }}]{% endfor %}", "[abc]"),
        ("{% for c in '' %}x{% else %}e{% endfor %}", "e"),
        ("{% for i in none %}x{% else %}e{% endfor %}", "e"),
        ("{% for i in 5 %}x{% else %}e{% endfor %}", "e"),
        ("{% for i in huge limit: 3 %}{{ i }}{% endfor %}", "012"),
        ("{% for i in huge offset: big %}{{ i }}{% else %}e{% endfor %}", "e"),
        ("{% for i in list %}{% if i == 3 %}{% break %}{% endif %}{{ i }}{% endfor %}", "12"),
        ("{% for i in list %}{% if i == 3 %}{% continue %}{% endif %}{{ i }}{% endfor %}", "1245"),
        ("{% for i in list %}{% for j in tags %}{% break %}{% endfor %}{{ i }}{% endfor %}", "12345"),
    ])
    func loops(source: String, expected: String) throws {
        #expect(try Rendering.render(source, globals) == expected)
    }

    @Test func forloopObject() throws {
        let source = """
            {% for t in tags %}{{ forloop.name }} {{ forloop.length }} {{ forloop.index }} {{ forloop.index0 }} \
            {{ forloop.rindex }} {{ forloop.rindex0 }} {{ forloop.first }} {{ forloop.last }}|{% endfor %}
            """
        #expect(try Rendering.render(source, globals) == "t-tags 2 1 0 2 1 true false|t-tags 2 2 1 1 0 false true|")
        let whole = "{% for t in tags limit: 1 %}{{ forloop }}{% assign f = forloop %}{% endfor %}{{ f.name }}"
        #expect(try Rendering.render(whole, globals) == "Liquid::ForloopDrop" + "t-tags")
        let table = "{% tablerow t in tags %}{{ tablerowloop }}{% endtablerow %}"
        #expect(try Rendering.render(table, globals).contains(">Liquid::TablerowloopDrop<"))
        let shadowed = "{% for forloop in tags %}{{ forloop }}{% endfor %}"
        #expect(try Rendering.render(shadowed, globals) == "xy")
        let shadowedInTable = "{% tablerow tablerowloop in tags %}{{ tablerowloop }}{% endtablerow %}"
        #expect(try Rendering.render(shadowedInTable, globals).contains(">x</td>"))
        #expect(
            try Rendering.render("{% for t in tags %}{{ forloop.missing }}{{ forloop[0] }}{% endfor %}", globals) == "")
    }

    @Test func parentloop() throws {
        let source =
            "{% for i in (1..2) %}{% for j in (1..2) %}{{ forloop.parentloop.index }}{{ forloop.index }} {% endfor %}{% endfor %}"
        #expect(try Rendering.render(source) == "11 12 21 22 ")
        let whole =
            "{% for i in (1..1) %}{% for j in (1..1) %}{{ forloop.parentloop.parentloop }}|{{ forloop.parentloop.length }}{% endfor %}{% endfor %}"
        #expect(try Rendering.render(whole) == "|1")
        let throughTablerow =
            "{% for i in (1..1) %}{% tablerow j in (1..1) %}{% for k in (1..1) %}{{ forloop.parentloop.index }}{% endfor %}{% endtablerow %}{% endfor %}"
        #expect(try Rendering.render(throughTablerow).contains(">1<"))
    }

    @Test func offsetContinueResumesWhereTheLastLoopStopped() throws {
        let source = """
            {% for i in list limit: 2 %}{{ i }}{% endfor %};\
            {% for i in list limit: 2 offset: continue %}{{ i }}{% endfor %};\
            {% for i in list offset: continue %}{{ i }}{% endfor %};\
            {% for i in list offset: continue %}{{ i }}{% else %}done{% endfor %}
            """
        #expect(try Rendering.render(source, globals) == "12;34;5;done")
        let other = "{% for i in list limit: 1 %}{% endfor %}{% for j in list offset: continue %}{{ j }}{% endfor %}"
        #expect(try Rendering.render(other, globals) == "12345")
    }

    @Test func loopVariablesLiveInTheLoopScope() throws {
        let source = "{% for i in (1..2) %}{% assign last = i %}{% endfor %}{{ i }}-{{ last }}"
        #expect(try Rendering.render(source) == "-2")
        #expect(
            try Rendering.render(
                "{% for i in (1..1) %}{% assign forloop = 'x' %}{{ forloop.index }}{% endfor %}{{ forloop }}") == "1x")
    }

    @Test func breakAndContinueOutsideALoopStopTheBlock() throws {
        #expect(try Rendering.render("a{% break %}b") == "a")
        #expect(try Rendering.render("a{% if true %}{% continue %}b{% endif %}c") == "a")
        #expect(
            try Rendering.render("{% for i in (1..3) %}{{ i }}{% if true %}{% break %}{% endif %}x{% endfor %}") == "1")
    }

    @Test(arguments: [
        "{% for i in list limit: 'x' %}{% endfor %}", "{% for i in list offset: true %}{% endfor %}",
        "{% for i in list limit: list %}{% endfor %}", "{% for i in (1.5..x) %}{% endfor %}",
        "{% for i in ('a'..x) %}{% endfor %}", "{% for i in list limit: 2.9 %}{% endfor %}",
        "{% for i in list offset: x %}{% endfor %}", "{% for i in list limit: '2.0' %}{% endfor %}",
        "{% for i in list limit: '08' %}{% endfor %}", "{% for i in (1..x) %}{% endfor %}",
    ])
    func invalidIntegersFail(source: String) {
        let error = Rendering.error(source, globals.merging(["x": 2.5]) { $1 })
        #expect(error?.kind == .argument)
        #expect(error?.message == "invalid integer")
    }

    @Test func rangeBoundsReadLikeRuby() throws {
        #expect(try Rendering.render("{% for i in (a..b) %}{{ i }}{% endfor %}", ["a": " 2x", "b": "+4"]) == "234")
        #expect(try Rendering.render("{% for i in (a..b) %}{{ i }}{% endfor %}", ["a": "x", "b": .null]) == "0")
        #expect(try Rendering.render("{% for i in (1.9..2) %}{{ i }}{% endfor %}") == "12")
        #expect(try Rendering.render("{% for i in ('2x'..nil) %}{{ i }}{% else %}e{% endfor %}") == "e")
        #expect(try Rendering.render("{% for i in (a..b) %}{{ i }}{% endfor %}", ["a": "1_0", "b": "11"]) == "1011")
        #expect(try Rendering.render("{% for i in (a..b) %}{{ i }}{% endfor %}", ["a": "-1", "b": "-"]) == "-10")
        #expect(Rendering.error("{{ (a..1) }}", ["a": "99999999999999999999"])?.message == "invalid integer")
    }

    /// Each source and output pair was rendered by Shopify Liquid 5.14.1 on Ruby 3.3, whose integers do not overflow.
    @Test(arguments: [
        ("-9223372036854775807", "-9223372036854775807", ""), ("-9223372036854775807", "9223372036854775807", ""),
        ("9223372036854775807", "-9223372036854775807", ""), ("9223372036854775807", "9223372036854775807", ""),
        ("1", "-9223372036854775807", ""), ("-1", "-1", ""), ("2", "9223372036854775807", "3"),
        ("-9223372036854775807", "9223372036854775807", ""), ("-2", "3", "1"),
    ])
    func offsetAndLimitAtTheEdgesOfIntSliceAsRubyDoes(offset: String, limit: String, expected: String) throws {
        let loop = "{% for i in (1..3) offset: \(offset) limit: \(limit) %}{{ i }}{% endfor %}"
        #expect(try Rendering.render(loop) == expected)
        let table = "{% tablerow i in (1..3) offset: \(offset) limit: \(limit) %}{{ i }}{% endtablerow %}"
        let cells = expected.enumerated().map { "<td class=\"col\($0.offset + 1)\">\($0.element)</td>" }.joined()
        #expect(try Rendering.render(table) == "<tr class=\"row1\">\n\(cells)</tr>\n")
    }

    @Test func dropsIterateTheirElements() throws {
        final class Shelf: LiquidDrop {
            func value(for key: String) -> LiquidValue? { nil }
            var liquidElements: [LiquidValue]? { ["p", "q"] }
        }
        final class Plain: LiquidDrop {
            func value(for key: String) -> LiquidValue? { nil }
        }
        #expect(
            try Rendering.render("{% for x in d %}{{ x }}{% endfor %}", ["d": .drop(AnyLiquidDrop(Shelf()))]) == "pq")
        #expect(
            try Rendering.render("{% for x in d %}{{ x }}{% else %}e{% endfor %}", ["d": .drop(AnyLiquidDrop(Plain()))])
                == "e")
    }
}
