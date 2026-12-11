import Liquid
import LiquidTestSupport
import Testing

/// `{% stolen_partial value %}`: tells analysis it renders `card` with its own expression and with an expression a
/// node of an earlier parse handed to the ``PartsStash``.
private struct StolenPartialTag: LiquidTag {
    static let name = "stolen_partial"

    struct Node: LiquidNode {
        let own: LiquidExpression
        let foreign: LiquidExpression?

        func render(into context: inout RenderContext) throws {}

        func analyze(into analysis: inout NodeAnalysis) {
            var arguments = [(name: "own", value: own)]
            if let foreign {
                arguments.append((name: "stolen", value: foreign))
            }
            analysis.renderPartial(named: "card", arguments: arguments)
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        Node(own: try parser.parseExpression(), foreign: PartsStash.current?.parts?.0)
    }
}

/// What analysis sees of partials custom tags render: a reference like `render`'s, and the partial followed in the
/// scope the tag renders it in.
@Suite("Custom partial analysis")
struct CustomPartialAnalysisTests {
    private func follow(_ source: String, _ partials: [String: String], limits: LiquidLimits = .untimed) throws
        -> TemplateAnalysis
    {
        try AnalysisTesting.analyze(source, partials: partials, following: true, limits: limits)
    }

    @Test func aLiteralNameIsListedWithTheArguments() throws {
        let analysis = try AnalysisTesting.analyze("x\n {% component 'card', title: product.title, size: 2 %}")
        let reference = try #require(analysis.partials.first)
        #expect(analysis.partials.count == 1)
        #expect(reference.kind == .render)
        #expect(reference.name == "card")
        #expect(reference.binding == nil)
        #expect(reference.alias == nil)
        #expect(reference.arguments.map(\.name) == ["title", "size"])
        #expect(
            reference.arguments.map(\.value.kind) == [
                .variable(VariableLookup([.key("product"), .key("title")])), .literal(.int(2)),
            ])
        #expect(reference.location.line == 2)
        #expect(reference.location.column == 2)
        #expect(analysis.globals.map(\.lookup.description) == ["product.title"])
        #expect(analysis.tags.map(\.name) == ["component"])
        #expect(analysis.problems.isEmpty)
    }

    @Test func aComputedNameIsListedWithoutAName() throws {
        let analysis = try AnalysisTesting.analyze("{% component handle, a: b %}")
        #expect(analysis.partials.map(\.name) == [nil])
        #expect(analysis.globals.map(\.lookup.description) == ["handle", "b"])
        #expect(analysis.problems.isEmpty)
    }

    @Test func aComputedNameIsAProblemWhenFollowing() throws {
        let analysis = try follow("{% component handle %}", [:])
        #expect(analysis.problems.map(\.kind) == [.dynamicPartialName])
        #expect(analysis.problems.first?.partialName == nil)
        #expect(analysis.problems.first?.location.column == 1)
    }

    @Test func thePartialIsFollowedInAnIsolatedScope() throws {
        let analysis = try follow(
            "{% assign mine = 1 %}{% component 'card', title: product.title %}",
            ["card": "{{ title }}{{ mine }}{{ site.name }}{% assign later = 1 %}{{ later }}"])
        #expect(analysis.globals.map(\.lookup.description) == ["product.title", "mine", "site.name"])
        #expect(analysis.locals.map(\.lookup.description) == ["title", "later"])
        let partialReads = analysis.variables.filter { $0.location.templateName == "card" }
        #expect(partialReads.map(\.lookup.description) == ["title", "mine", "site.name", "later"])
    }

    @Test func whatThePartialAssignsStaysInside() throws {
        let analysis = try follow("{% component 'card' %}{{ later }}", ["card": "{% assign later = 1 %}"])
        #expect(analysis.globals.map(\.lookup.description) == ["later"])
    }

    @Test func variablesTheNodeComputesAreLocalInThePartial() throws {
        let analysis = try follow(
            "{% layout 'frame' %}{{ page.title }}{% endlayout %}", ["frame": "<main>{{ content }}{{ footer }}</main>"])
        #expect(analysis.globals.map(\.lookup.description) == ["page.title", "footer"])
        #expect(analysis.locals.map(\.lookup.description) == ["content"])
        #expect(analysis.partials.map(\.name) == ["frame"])
        #expect(analysis.partials.first?.arguments.isEmpty == true)
    }

    @Test func partialsInsideAreFollowedToo() throws {
        let analysis = try follow(
            "{% component 'a' %}", ["a": "{% render 'b', x: 1 %}", "b": "{% component 'c' %}{{ x }}", "c": "{{ y }}"])
        #expect(analysis.partials.map(\.name) == ["a", "b", "c"])
        #expect(analysis.partials.map(\.location.templateName) == ["test", "a", "b"])
        #expect(analysis.globals.map(\.lookup.description) == ["y"])
        #expect(analysis.locals.map(\.lookup.description) == ["x"])
    }

    @Test func includeInsideIsNotFollowed() throws {
        let analysis = try follow("{% component 'a' %}", ["a": "{% include 'b' %}", "b": "{{ y }}"])
        #expect(analysis.problems.map(\.kind) == [.includeNotAllowed])
        #expect(analysis.globals.map(\.lookup.description) == ["b"])
    }

    @Test func aMissingPartialIsAProblem() throws {
        let analysis = try follow("{% component 'nope' %}", [:])
        #expect(analysis.problems.map(\.kind) == [.partialNotFound])
        #expect(analysis.problems.first?.partialName == "nope")
    }

    @Test func cyclesEnd() throws {
        let analysis = try follow("{% component 'self' %}", ["self": "{{ a }}{% component 'self' %}"])
        #expect(analysis.partials.count == 2)
        #expect(analysis.globals.map(\.lookup.description) == ["a"])
        #expect(analysis.problems.isEmpty)
    }

    @Test func partialDepthBoundsFollowing() throws {
        let partials = [
            "a": "{% component 'b' %}", "b": "{% component 'c' %}", "c": "{% component 'd' %}", "d": "{{ d }}",
        ]
        let shallow = try follow(
            "{% component 'a' %}", partials, limits: LiquidLimits(maxPartialDepth: 2, maxRenderDuration: nil))
        #expect(shallow.problems.map(\.kind) == [.limitExceeded(.partialDepth)])
        #expect(shallow.problems.first?.partialName == "c")
        let deep = try follow(
            "{% component 'a' %}", partials, limits: LiquidLimits(maxPartialDepth: 4, maxRenderDuration: nil))
        #expect(deep.problems.isEmpty)
        #expect(deep.globals.map(\.lookup.description) == ["d"])
    }

    @Test func nestingBoundsFollowingAsRenderingDoes() throws {
        // Each partial a custom tag renders takes one level more than a `render` partial, as the renderer counts it.
        var partials: [String: String] = [:]
        for index in 0..<60 {
            partials["p\(index)"] = "{% component 'p\(index + 1)' %}"
        }
        let analysis = try follow(
            "{% component 'p0' %}", partials, limits: LiquidLimits(maxPartialDepth: 1_000, maxRenderDuration: nil))
        #expect(analysis.problems.map(\.kind) == [.limitExceeded(.partialDepth)])
        let environment = try AnalysisTesting.environment(
            limits: LiquidLimits(maxPartialDepth: 1_000, maxRenderDuration: nil), partials: partials)
        let error = thrownLiquidError { try environment.parse("{% component 'p0' %}").render() }
        // Both stop at the same partial: analysis does not follow it, and rendering fails as its body opens.
        #expect(error?.kind == .limitExceeded(.partialDepth))
        #expect(analysis.problems.first?.partialName == "p31")
        #expect(error?.location?.templateName == "p31")
    }

    @Test func renderScoreBoundsFollowing() throws {
        let analysis = try follow(
            "{% component 'big' %}", ["big": String(repeating: "x", count: 1_000)],
            limits: LiquidLimits(maxRenderScore: 500, maxRenderDuration: nil))
        #expect(analysis.problems.map(\.kind) == [.limitExceeded(.renderScore)])
    }

    @Test func argumentsOfAnotherNodeAreNeitherReadNorListed() throws {
        let environment = try AnalysisTesting.environment(tags: [ForeignPartsBlock.self, StolenPartialTag.self])
        let analysis = try PartsStash.$current.withValue(PartsStash()) {
            _ = try environment.parse("{% foreign secret %}{% endforeign %}")
            return try environment.parse("{% stolen_partial mine %}").analyze()
        }
        #expect(analysis.partials.first?.arguments.map(\.name) == ["own"])
        #expect(analysis.globals.map(\.lookup.description) == ["mine"])
    }

    @Test func theWalkShowsTheTagButNotThePartial() throws {
        var names = NameRecorder()
        try AnalysisTesting.environment(partials: ["card": "{{ a }}"]).parse("{% component 'card' %}").walk(&names)
        #expect(names.names == ["component"])
    }
}

/// Records the name of every node a walk visits.
private struct NameRecorder: TemplateVisitor {
    var names: [String] = []

    mutating func visit(_ node: SyntaxNode) -> VisitAction {
        names.append(node.name ?? "\(node.kind)")
        return .visitChildren
    }
}
