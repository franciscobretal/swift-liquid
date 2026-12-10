import Liquid
import LiquidTestSupport
import Testing

/// `{% names %}…{% endnames %}` with any of three clauses: writes the names of the clauses it was given.
private struct ClauseNamesBlock: LiquidBlock {
    static let name = "names"
    static let clauseNames: Set<String> = ["else", "elsif", "when"]

    struct Node: LiquidNode {
        let names: [String]

        func render(into context: inout RenderContext) throws {
            try context.write(.string(names.joined(separator: ",")))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        Node(names: parser.clauses.map(\.name))
    }
}

@Suite("Custom blocks")
struct CustomBlockTests {
    private func render(_ source: String, _ globals: [String: LiquidValue] = [:]) throws -> String {
        try ExtensionTesting.render(source, globals)
    }

    private func parseError(_ source: String, _ mode: SyntaxMode = .strict) -> LiquidError? {
        thrownLiquidError { try ExtensionTesting.environment(mode).parse(source, name: "test") }
    }

    @Test func aBodyRendersAsOftenAsTheNodeAsks() throws {
        #expect(try render("{% repeat 3 %}<{{ index }}>{% endrepeat %}") == "<1><2><3>")
        #expect(try render("{% repeat n %}x{% else %}none{% endrepeat %}", ["n": 0]) == "none")
        #expect(try render("{% repeat n %}x{% endrepeat %}", ["n": "2"]) == "")
    }

    @Test func clausesDivideTheBody() throws {
        let source = "{% only_if a %}A{% otherwise %}B{% otherwise %}C{% endonly_if %}"
        #expect(try render(source, ["a": true]) == "A")
        #expect(try render(source, ["a": false]) == "BC")
        #expect(try render("{% only_if a %}{% endonly_if %}", ["a": true]) == "")
    }

    @Test func blocksNestInThemselvesAndInStandardBlocks() throws {
        let source = """
            {% for row in (1..2) %}{% repeat 2 %}{% if index == 2 %}{% repeat 1 %}{{ row }}{{ index }};\
            {% endrepeat %}{% endif %}{% endrepeat %}{% endfor %}
            """
        #expect(try render(source) == "11;21;")
    }

    @Test func bodyVariablesHideOuterOnesOnlyInTheBody() throws {
        let source = "{{ index }}{% repeat 1 %}{{ index }}{% assign kept = index %}{% endrepeat %}{{ index }}{{ kept }}"
        #expect(try render(source, ["index": "x"]) == "x1x1")
    }

    @Test func clauseMarkupIsTheBlocksToRead() throws {
        let error = parseError("{% only_if a %}{% otherwise junk %}{% endonly_if %}")
        #expect(error?.message == "Expected the end of the markup but found 'junk'")
        #expect(error?.location?.column == 29)
        let twoElses = parseError("{% repeat 1 %}{% else %}{% else %}{% endrepeat %}")
        #expect(twoElses?.message == "repeat takes one else")
        #expect(twoElses?.location?.line == 1)
        #expect(twoElses?.location?.column == 33)
    }

    @Test func blockErrorsFollowShopifysWording() {
        #expect(parseError("{% repeat 1 %}")?.message == "'repeat' tag was never closed")
        #expect(
            parseError("{% repeat 1 %}{% endfor %}")?.message
                == "'endfor' is not a valid delimiter for repeat tags. use endrepeat")
        #expect(parseError("{% repeat 1 %}{% otherwise %}{% endrepeat %}")?.message == "Unknown tag 'otherwise'")
        #expect(
            parseError("{% only_if a %}{% else %}{% endonly_if %}")?.message == "only_if tag does not expect 'else' tag"
        )
        #expect(parseError("{% endrepeat %}")?.message == "Unknown tag 'endrepeat'")
        #expect(parseError("{% if a %}{% repeat 1 %}{% endif %}{% endrepeat %}")?.kind == .syntax)
    }

    @Test func theOpeningMarkupIsParsedWhenTheBlockCloses() {
        let error = parseError("{% repeat %}{% endrepeat %}")
        #expect(error?.message == "Expected an expression but the markup ended")
        #expect(error?.location?.column == 11)
    }

    @Test func warningsAreInSourceOrderThoughTheMarkupIsParsedLast() throws {
        let source = "{{ a b }}{% repeat @n %}{{ c d }}{% only_if x %}{% otherwise ! %}{% endonly_if %}{% endrepeat %}"
        let template = try ExtensionTesting.environment(.warn).parse(source)
        #expect(template.warnings.compactMap { $0.location?.column } == [6, 20, 30, 62])
    }

    @Test func clausesKnowTheirNames() throws {
        let environment = try Environment(tags: [ClauseNamesBlock.self])
        let source = "{% names %}a{% when 1 %}b{% else %}{% elsif x %}{% when %}{% endnames %}"
        #expect(try environment.parse(source).render() == "when,else,elsif,when")
    }

    @Test func markupAfterTheEndTagIsIgnored() throws {
        #expect(try render("{% repeat 1 %}a{% endrepeat anything %}") == "a")
    }

    @Test func aBlockWhoseBodiesAreBlankIsBlankAsInShopify() throws {
        #expect(try render("[{% if true %} {% repeat 1 %} {% endrepeat %} {% endif %}]") == "[ ]")
        #expect(try render("[{% for i in (1..2) %} {% repeat 1 %} {% else %} {% endrepeat %} {% endfor %}]") == "[  ]")
        #expect(
            try render("[{% unless false %} {% repeat 1 %}{% assign a = 1 %} {% endrepeat %} {% endunless %}]") == "[ ]"
        )
    }

    @Test func aBlockWithTextInAnyBodyIsNotBlank() throws {
        #expect(try render("[{% if true %} {% repeat 1 %} {% else %}x{% endrepeat %} {% endif %}]") == "[   ]")
        #expect(try render("[{% if true %} {% repeat 1 %}x{% endrepeat %} {% endif %}]") == "[ x ]")
    }

    @Test func tagsWithoutABodyAreNeverBlank() throws {
        let environment = try ExtensionTesting.environment()
        #expect(try ExtensionTesting.render("[{% if true %} {% loud '' %} {% endif %}]", in: environment) == "[  ]")
    }

    @Test func blocksNestWithinTheParseDepth() throws {
        let limits = LiquidLimits(maxParseDepth: 5, maxRenderDuration: nil)
        let environment = try ExtensionTesting.environment(limits: limits)
        let nested = { (count: Int) in
            String(repeating: "{% repeat 1 %}", count: count) + "x" + String(repeating: "{% endrepeat %}", count: count)
        }
        #expect(try ExtensionTesting.render(nested(5), in: environment) == "x")
        let error = thrownLiquidError { try environment.parse(nested(6)) }
        #expect(error?.kind == .limitExceeded(.parseDepth))
    }

    @Test func breakAndContinueReachTheEnclosingLoop() throws {
        let source = """
            {% for i in (1..4) %}{% only_if i == 2 %}{% continue %}{% endonly_if %}\
            {% only_if i == 4 %}{% break %}{% endonly_if %}{{ i }}{% endfor %}
            """
        #expect(try render(source) == "13")
        let afterBreak =
            "{% for i in (1..3) %}{% only_if true %}{% break %}{% otherwise %}{% endonly_if %}{{ i }}{% endfor %}"
        #expect(try render(afterBreak) == "")
    }

    @Test func aLoopBlockHandlesItsOwnInterrupts() throws {
        let source = """
            {% for i in (1..2) %}{% repeat 4 %}{% if index == 2 %}{% continue %}{% endif %}\
            {% if index == 4 %}{% break %}{% endif %}{{ index }}{% endrepeat %};{% endfor %}
            """
        #expect(try render(source) == "13;13;")
    }

    @Test func aNodeMayInterruptTheEnclosingLoop() throws {
        #expect(try render("{% for i in (1..3) %}{{ i }}{% hostile stop %}{% endfor %}") == "1")
        #expect(try render("{% for i in (1..3) %}{% hostile skip %}{{ i }}{% endfor %}") == "")
        #expect(try render("{% hostile stop %}after") == "")
    }

    @Test func capturedBodiesKeepTheirEscaping() throws {
        let html = try ExtensionTesting.environment(escaping: .html)
        let source = "{% loud_block %}<b>{{ name }}</b>{% endloud_block %}"
        #expect(try ExtensionTesting.render(source, ["name": "a&b"], in: html) == "<B>A&AMP;B</B>")
        #expect(try render(source, ["name": "a&b"]) == "<B>A&B</B>")
        let interrupted = "{% for i in (1..2) %}{% loud_block %}{{ i }}{% break %}{% endloud_block %}{% endfor %}"
        #expect(try render(interrupted) == "1")
    }
}
