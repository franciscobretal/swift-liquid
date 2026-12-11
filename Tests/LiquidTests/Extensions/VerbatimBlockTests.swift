import Liquid
import LiquidTestSupport
import Testing

/// `{% many %}…{% endmany %}`: a verbatim block that declares a clause, which it cannot have.
private struct ClausedVerbatimBlock: LiquidBlock {
    static let name = "many"
    static let bodyIsVerbatim = true
    static let clauseNames: Set<String> = ["or"]

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        try LoudTag.parse(&parser)
    }
}

/// Custom blocks whose bodies are kept as written, as `raw` keeps its body.
@Suite("Verbatim blocks")
struct VerbatimBlockTests {
    private func environment(
        _ mode: SyntaxMode = .strict, escaping: OutputEscaping = .none, limits: LiquidLimits = .untimed
    ) throws -> Environment {
        try Environment(
            limits: limits, syntax: mode, outputEscaping: escaping,
            tags: [HighlightBlock.self, VerbatimProbeBlock.self, ParsedProbeBlock.self, NameTag.self, LoudTag.self])
    }

    private func render(_ source: String, _ globals: [String: LiquidValue] = [:], in environment: Environment? = nil)
        throws -> String
    {
        try (environment ?? self.environment()).parse(source, name: "test").render(globals)
    }

    private func failure(_ source: String, in environment: Environment? = nil) throws -> LiquidError? {
        let environment = try environment ?? self.environment()
        return thrownLiquidError { try environment.parse(source, name: "test").render() }
    }

    @Test func bodyRendersAsWritten() throws {
        let source = "{% highlight %}{{ product.title }}{% if %}{% endfor %}{{ x | no_such_filter }}{% endhighlight %}"
        #expect(
            try render(source, ["product": ["title": "Hat"]])
                == "{{ product.title }}{% if %}{% endfor %}{{ x | no_such_filter }}")
    }

    @Test func bodyIsNotEscaped() throws {
        let environment = try environment(escaping: .html)
        #expect(try render("{% highlight '<b>' %}<i>&</i>{% endhighlight %}", in: environment) == "[&lt;b&gt;]<i>&</i>")
    }

    @Test func blockReadsItsMarkupAndItsBodyText() throws {
        #expect(try render("{% highlight 'liquid' %}{{ a }}{% endhighlight %}") == "[liquid]{{ a }}")
        #expect(try render("{% probe %} {{ a }} {% endprobe %}") == "probe: {{ a }} ")
        #expect(try render("{% probe %}{% endprobe %}") == "probe:")
    }

    @Test func verbatimBodyIsNilForOtherTags() throws {
        #expect(try render("{% probe_parsed %}{{ 'a' }}{% endprobe_parsed %}") == "probe_parsed:nil")
        #expect(try render("{% name_of %}") == "name_of:nil")
    }

    @Test func markupErrorsAreTheBlocks() throws {
        let error = try failure("{% highlight 'a' 'b' %}x{% endhighlight %}")
        #expect(error?.kind == .syntax)
        #expect(error?.location?.column == 18)
        #expect(try render("{% highlight 'a' 'b' %}x{% endhighlight %}", in: environment(.lax)) == "[a]x")
    }

    @Test func endTagMustFollow() throws {
        let error = try failure("a\n {% highlight %}{{ x }}")
        #expect(error?.message == "'highlight' tag was never closed")
        #expect(error?.location?.line == 2)
        #expect(error?.location?.column == 2)
        #expect(
            try failure("{% highlight %}{% highlight %}{% endhighlight %}{% endhighlight %}")?.message
                == "Unknown tag 'endhighlight'")
    }

    @Test func whitespaceControlMatchesRaw() throws {
        let raw = try render("a {%- raw -%}  b  {%- endraw -%} c")
        #expect(try render("a {%- highlight -%}  b  {%- endhighlight -%} c") == raw)
        #expect(raw == "a  b  c")
    }

    @Test func emptyBodyIsBlankAsRawsIs() throws {
        #expect(try render("{% if true %} {% highlight %}{% endhighlight %} {% endif %}") == "")
        #expect(try render("{% if true %} {% raw %}{% endraw %} {% endif %}") == "")
        #expect(try render("{% if true %} {% highlight %} {% endhighlight %} {% endif %}") == "   ")
        #expect(try render("{% if true %} {% raw %} {% endraw %} {% endif %}") == "   ")
    }

    @Test func blocksWithClausesCannotKeepTheirBodies() {
        let error = thrownLiquidError { try Environment(tags: [ClausedVerbatimBlock.self]) }
        #expect(error?.kind == .argument)
        #expect(error?.message == "The block 'many' keeps its body as written, so it cannot have clauses")
        let renamed = thrownLiquidError { try Environment(tags: ["several": ClausedVerbatimBlock.self]) }
        #expect(renamed?.message == "The block 'several' keeps its body as written, so it cannot have clauses")
    }

    @Test func insideLiquidTheBodyIsNeverClosed() throws {
        #expect(
            try failure("{% liquid highlight\necho 1\nendhighlight %}")?.message == "'highlight' tag was never closed")
    }

    @Test func nestsInsideOtherBlocks() throws {
        let source = "{% for i in (1..2) %}{% highlight i %}{{ i }}{% endhighlight %}{% endfor %}"
        #expect(try render(source) == "[1]{{ i }}[2]{{ i }}")
    }

    /// Nothing is parsed inside a verbatim body, so, like `raw`, the block takes no level of parse depth.
    @Test func parseDepthDoesNotCountTheBlockAsRawDoesNot() throws {
        let environment = try environment(limits: LiquidLimits(maxParseDepth: 2, maxRenderDuration: nil))
        let fits = "{% if true %}{% if true %}{% highlight %}x{% endhighlight %}{% endif %}{% endif %}"
        #expect(try render(fits, in: environment) == "x")
        #expect(try render(fits.replacingOccurrences(of: "highlight", with: "raw"), in: environment) == "x")
        let tooDeep =
            "{% if true %}{% if true %}{% if true %}{% highlight %}x{% endhighlight %}{% endif %}{% endif %}{% endif %}"
        let error = try failure(tooDeep, in: environment)
        #expect(error?.kind == .limitExceeded(.parseDepth))
        #expect(error?.location?.column == 27)
    }

    /// A comment inside `{% liquid %}` skips its lines without reading them as tags, except `raw`, as Ruby does: a
    /// verbatim block's name there is ignored.
    @Test func insideLiquidCommentsTheNameIsIgnored() throws {
        #expect(try render("{% liquid comment\nhighlight\nendcomment\necho 'x' %}") == "x")
        #expect(try render("{% liquid # highlight\necho 'x' %}") == "x")
        #expect(try render("{% liquid comment\nendhighlight\nendcomment\necho 'x' %}") == "x")
    }

    @Test func outputLimitCountsTheBody() throws {
        let environment = try environment(limits: LiquidLimits(maxOutputBytes: 8, maxRenderDuration: nil))
        #expect(try render("{% highlight %}12345678{% endhighlight %}", in: environment) == "12345678")
        let error = try failure("{% highlight %}123456789{% endhighlight %}", in: environment)
        #expect(error?.kind == .limitExceeded(.outputBytes))
    }

    @Test func renderScoreCountsTheBody() throws {
        let body = String(repeating: "{{ x }}", count: 1_000)
        let environment = try environment(limits: LiquidLimits(maxRenderScore: 100, maxRenderDuration: nil))
        let error = try failure("{% highlight %}\(body){% endhighlight %}", in: environment)
        #expect(error?.kind == .limitExceeded(.renderScore))
        #expect(try render("{% highlight %}{{ x }}{% endhighlight %}", in: environment) == "{{ x }}")
    }

    @Test func sourceLimitCountsTheBody() throws {
        let environment = try environment(limits: LiquidLimits(maxSourceBytes: 64, maxRenderDuration: nil))
        let body = String(repeating: "x", count: 64)
        let error = thrownLiquidError { try environment.parse("{% highlight %}\(body){% endhighlight %}") }
        #expect(error?.kind == .limitExceeded(.sourceBytes))
    }

    @Test func analysisSeesTheBodyAsText() throws {
        let template = try environment().parse(
            "{% highlight lang %}{{ product.title | upcase }}{% assign a = 1 %}{% endhighlight %}{{ a }}")
        let analysis = template.analyze()
        #expect(analysis.variables.map(\.lookup.description) == ["lang", "a"])
        #expect(analysis.variables.allSatisfy { $0.isGlobal })
        #expect(analysis.filters.isEmpty)
        #expect(analysis.tags.map(\.name) == ["highlight"])
    }

    @Test func walkShowsTheBodyAsText() throws {
        var visitor = KindRecorder()
        try environment().parse("{% highlight %}{{ a }}{% endhighlight %}").walk(&visitor)
        #expect(visitor.kinds == ["tag highlight", "text"])
    }

    @Test(arguments: [
        ("{% highlight %}", "{%endhighlight"), ("{% highlight %}", "{{x%}"), ("{% highlight %}", "{{ {%"),
    ])
    func unclosedBodiesTakeLinearTime(prefix: String, unit: String) throws {
        let environment = try environment(limits: LiquidLimits(maxSourceBytes: 16 << 20, maxRenderDuration: nil))
        let growth = Scaling.leastGrowth(below: 32) {
            Scaling.parseGrowth(base: 64 * 1024, in: environment) {
                prefix + String(repeating: unit, count: $0 / unit.utf8.count)
            }
        }
        #expect(growth < 32, "\(prefix)\(unit)… grew \(growth)×")
    }

    @Test func closedBodiesTakeLinearTime() throws {
        let environment = try environment(limits: LiquidLimits(maxSourceBytes: 16 << 20, maxRenderDuration: nil))
        let unit = "{% highlight %}{{ a }}{% if %}{% endhighlight %}"
        let growth = Scaling.leastGrowth(below: 32) {
            Scaling.parseGrowth(base: 64 * 1024, in: environment) {
                String(repeating: unit, count: $0 / unit.utf8.count)
            }
        }
        #expect(growth < 32, "\(unit)… grew \(growth)×")
    }
}

/// Records the kind and name of every node a walk visits.
private struct KindRecorder: TemplateVisitor {
    var kinds: [String] = []

    mutating func visit(_ node: SyntaxNode) -> VisitAction {
        kinds.append(
            [node.kind == .text ? "text" : "\(node.kind)", node.name].compactMap { $0 }.joined(separator: " "))
        return .visitChildren
    }
}
