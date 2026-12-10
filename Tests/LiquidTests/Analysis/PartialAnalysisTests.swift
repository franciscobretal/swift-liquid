import Liquid
import LiquidTestSupport
import Testing

/// Partial references, and following partials with the scope each kind renders in.
@Suite("Partial analysis")
struct PartialAnalysisTests {
    private struct ThrowingSource: PartialSource {
        struct Failure: Error {}

        func partial(named name: String) throws -> PartialContent? {
            guard name != "liquid" else {
                throw LiquidError(kind: .argument, message: "refused", location: nil)
            }
            throw Failure()
        }
    }

    private struct ParsedSource: PartialSource {
        let template: Template

        func partial(named name: String) throws -> PartialContent? {
            .template(template)
        }
    }

    private func follow(_ source: String, _ partials: [String: String], limits: LiquidLimits = .default) throws
        -> TemplateAnalysis
    {
        try AnalysisTesting.analyze(source, partials: partials, following: true, limits: limits)
    }

    @Test func renderReferencesListTheirNameBindingAliasAndArguments() throws {
        let analysis = try AnalysisTesting.analyze(
            "{% render 'card' with product as item, size: 2, label: settings.label %}")
        let reference = try #require(analysis.partials.first)
        #expect(reference.kind == .render)
        #expect(reference.name == "card")
        #expect(reference.alias == "item")
        let product = ExpressionSummary.Kind.variable(VariableLookup([.key("product")]))
        guard case .with(let value)? = reference.binding else {
            Issue.record("expected a with binding: \(String(describing: reference.binding))")
            return
        }
        #expect(value.kind == product)
        #expect(reference.arguments.map(\.name) == ["size", "label"])
        #expect(
            reference.arguments.map(\.value.kind) == [
                .literal(.int(2)), .variable(VariableLookup([.key("settings"), .key("label")])),
            ])
        #expect(analysis.globals.map(\.lookup.description) == ["product", "settings.label"])
        #expect(analysis.problems.isEmpty)
    }

    @Test func forBindingsAreListed() throws {
        let analysis = try AnalysisTesting.analyze("{% render 'card' for products %}")
        guard case .for(let value)? = analysis.partials.first?.binding else {
            Issue.record("expected a for binding")
            return
        }
        #expect(value.variables == [VariableLookup([.key("products")])])
        #expect(value.filters.isEmpty)
    }

    @Test func includeWithoutAValueReadsTheVariableNamedLikeThePartial() throws {
        let analysis = try AnalysisTesting.analyze("{% include 'product' %}{% include 'card' with x %}")
        #expect(analysis.globals.map(\.lookup.description) == ["product", "x"])
        #expect(analysis.partials.map(\.kind) == [.include, .include])
    }

    @Test func dynamicNamesAreMarkedAndTheirVariablesRead() throws {
        let analysis = try AnalysisTesting.analyze("{% include section.partial %}")
        #expect(analysis.partials.map(\.name) == [nil])
        #expect(analysis.globals.map(\.lookup.description) == ["section.partial"])
        let followed = try follow("{% include section.partial %}", ["x": ""])
        #expect(followed.problems.map(\.kind) == [.dynamicPartialName])
        #expect(followed.problems.first?.partialName == nil)
    }

    @Test func renderPartialsSeeOnlyTheirArgumentsAndTheGlobals() throws {
        let partials = ["card": "{{ title }}{{ caller }}{{ item }}{% assign inner = 1 %}{{ inner }}{% increment n %}"]
        let source = "{% assign caller = 1 %}{% increment n %}{% render 'card', title: caller %}{{ inner }}{{ n }}"
        let analysis = try follow(source, partials)
        #expect(
            analysis.globals.map { "\($0.location.templateName):\($0.lookup)" } == [
                "test:n", "card:caller", "card:item", "card:n", "test:inner",
            ])
        #expect(
            analysis.locals.map { "\($0.location.templateName):\($0.lookup)" } == [
                "test:caller", "card:title", "card:inner", "test:n",
            ])
    }

    @Test func renderBindsItsValueUnderTheAliasOrTheLastPartOfTheName() throws {
        let partials = [
            "cards/product": "{{ product }}{{ forloop }}", "line": "{{ entry }}{{ forloop.index }}{{ line }}",
        ]
        let with = try follow("{% render 'cards/product' with p %}", partials)
        #expect(with.locals.map(\.lookup.description) == ["product"])
        #expect(with.globals.map(\.lookup.description) == ["p", "forloop"])
        let loop = try follow("{% render 'line' for entries as entry %}", partials)
        #expect(loop.locals.map(\.lookup.description) == ["entry", "forloop.index"])
        #expect(loop.globals.map(\.lookup.description) == ["entries", "line"])
        let bare = try follow("{% render 'cards/product' %}", partials)
        #expect(bare.globals.map(\.lookup.description) == ["product", "forloop"])
    }

    @Test func includeSharesTheCallersScope() throws {
        let partials = [
            "row": "{{ caller }}{{ size }}{{ row }}{{ forloop.index }}{% assign made = 1 %}{% increment n %}"
        ]
        let source =
            "{% assign caller = 1 %}{% for i in list %}{% include 'row', size: 2 %}{% endfor %}{{ made }}{{ size }}{{ n }}"
        let analysis = try follow(source, partials)
        #expect(
            analysis.locals.map { "\($0.location.templateName):\($0.lookup)" } == [
                "row:caller", "row:size", "row:row", "row:forloop.index", "test:made", "test:n",
            ])
        #expect(
            analysis.globals.map { "\($0.location.templateName):\($0.lookup)" } == [
                "test:list", "test:row", "row:n", "test:size",
            ])
    }

    @Test func partialEntriesAreLocatedInThePartial() throws {
        let analysis = try follow("{% render 'a' %}", ["a": "\n  {{ x | upcase }}{% if y %}{% endif %}"])
        #expect(analysis.variables.map(\.location.description) == ["a:2:3", "a:2:19"])
        #expect(analysis.filters.map(\.location.description) == ["a:2:10"])
        #expect(analysis.tags.map(\.location.description) == ["test:1:1", "a:2:19"])
    }

    @Test func partialsInsideFollowedPartialsAreListedAndFollowed() throws {
        let analysis = try follow("{% render 'a' %}", ["a": "{% render 'b', v: 1 %}", "b": "{{ v }}{{ w }}"])
        #expect(analysis.partials.map(\.name) == ["a", "b"])
        #expect(analysis.partials.map(\.location.templateName) == ["test", "a"])
        #expect(analysis.locals.map(\.lookup.description) == ["v"])
        #expect(analysis.globals.map(\.lookup.description) == ["w"])
    }

    @Test func aPartialCycleEnds() throws {
        let partials = ["a": "{{ x }}{% include 'b' %}", "b": "{{ y }}{% include 'a' %}{% render 'b' %}"]
        let analysis = try follow("{% include 'a' %}", partials)
        #expect(analysis.problems.isEmpty)
        #expect(Set(analysis.globals.map(\.lookup.description)) == ["a", "x", "b", "y"])
        let recursive = try follow("{% render 'self' %}", ["self": "{{ z }}{% render 'self' %}"])
        #expect(recursive.globals.map(\.lookup.description) == ["z"])
        #expect(recursive.problems.isEmpty)
    }

    @Test func aRepeatedPartialIsListedOnce() throws {
        let source = "{% render 'p' %}{% render 'p' %}{% for i in (1..3) %}{% render 'p' %}{% endfor %}"
        let analysis = try follow(source, ["p": "{{ q | upcase }}"])
        #expect(analysis.globals.map(\.lookup.description) == ["q"])
        #expect(analysis.filters.count == 1)
        #expect(analysis.partials.count == 3)
    }

    @Test func aRenderedPartialIsAnalysedAgainForOtherArguments() throws {
        let analysis = try follow("{% render 'p' %}{% render 'p', q: 1 %}", ["p": "{{ q }}"])
        #expect(analysis.variables.map(\.isGlobal) == [true, false])
    }

    @Test func missingPartialsAreProblems() throws {
        let analysis = try follow("{% render 'missing' %}\n{% include 'missing' %}", ["other": ""])
        #expect(analysis.problems.map(\.kind) == [.partialNotFound, .partialNotFound])
        #expect(analysis.problems.map(\.partialName) == ["missing", "missing"])
        #expect(analysis.problems.map(\.location.line) == [1, 2])
        let unsourced = try Environment().parse("{% render 'a' %}").analyze(followingPartials: true)
        #expect(unsourced.problems.map(\.kind) == [.partialNotFound])
    }

    @Test func partialsThatFailToLoadOrParseAreProblems() throws {
        let throwing = Environment(partials: ThrowingSource())
        let problems = try throwing.parse("{% render 'liquid' %}{% render 'other' %}").analyze(followingPartials: true)
            .problems
        #expect(problems.map(\.kind) == [.partialFailed, .partialFailed])
        #expect(problems.map(\.error?.message) == ["refused", "Failure()"])
        #expect(problems.map(\.error?.location?.column) == [1, 22])
        let broken = try follow("{% render 'broken' %}", ["broken": "{% if %}"])
        #expect(broken.problems.map(\.kind) == [.partialFailed])
        #expect(broken.problems.first?.error?.location?.templateName == "broken")
    }

    @Test func partialsNotFollowedReportNoProblems() throws {
        let analysis = try AnalysisTesting.analyze("{% render 'missing' %}{% include name %}")
        #expect(analysis.problems.isEmpty)
    }

    @Test func parsedPartialsAreAnalysedUnderTheirOwnName() throws {
        let partial = try Environment().parse("{{ inside }}", name: "cached/card")
        let environment = Environment(partials: ParsedSource(template: partial))
        let analysis = try environment.parse("{% render 'card' %}").analyze(followingPartials: true)
        #expect(analysis.globals.map(\.location.templateName) == ["cached/card"])
    }

    @Test func partialsNestNoDeeperThanTheLimit() throws {
        let partials = Dictionary(
            uniqueKeysWithValues: (0..<10).map { ("p\($0)", "{{ v\($0) }}{% render 'p\($0 + 1)' %}") })
        let analysis = try follow("{% render 'p0' %}", partials, limits: LiquidLimits(maxPartialDepth: 3))
        #expect(analysis.globals.map(\.lookup.description) == ["v0", "v1", "v2"])
        #expect(analysis.problems.map(\.kind) == [.limitExceeded(.partialDepth)])
        #expect(analysis.problems.map(\.partialName) == ["p3"])
        #expect(analysis.problems.first?.location.templateName == "p2")
    }

    @Test func followingStopsWhenTheScoreIsSpent() throws {
        let partials = Dictionary(
            uniqueKeysWithValues: (0..<50).map { ("p\($0)", String(repeating: "{{ x }}", count: 20)) })
        let source = (0..<50).map { "{% render 'p\($0)' %}" }.joined()
        let analysis = try follow(source, partials, limits: LiquidLimits(maxRenderScore: 300))
        let followed = Set(analysis.variables.map(\.location.templateName))
        #expect(followed.count > 1 && followed.count < 50)
        #expect(analysis.problems.allSatisfy { $0.kind == .limitExceeded(.renderScore) })
        #expect(analysis.problems.count == 50 - followed.count)
        let generous = try follow(source, partials)
        #expect(generous.problems.isEmpty)
    }
}
