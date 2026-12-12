import Foundation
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
            "row": "{{ caller }}{{ size }}{{ row }}{{ forloop.index }}{% assign made = 1 %}{{ made }}{% increment n %}"
        ]
        let source =
            "{% assign caller = 1 %}{% for i in list %}{% include 'row', size: 2 %}{% endfor %}{{ made }}{{ size }}{{ n }}"
        let analysis = try follow(source, partials)
        #expect(
            analysis.locals.map { "\($0.location.templateName):\($0.lookup)" } == [
                "row:caller", "row:size", "row:row", "row:forloop.index", "row:made",
            ])
        #expect(
            analysis.globals.map { "\($0.location.templateName):\($0.lookup)" } == [
                "test:list", "test:row", "row:n", "test:made", "test:size", "test:n",
            ])
    }

    @Test func whatAnIncludeAssignsIsOnlyPossiblyAssignedAfterIt() throws {
        // An include of an empty array renders nothing, so the caller may still read the global.
        let analysis = try follow("{% include 'set' for list %}{{ secret }}", ["set": "{% assign secret = 1 %}"])
        #expect(analysis.globals.map(\.lookup.description) == ["list", "secret"])
    }

    @Test func includeArgumentsReadTheArgumentsBeforeThem() throws {
        let analysis = try AnalysisTesting.analyze("{% include 'p', a: 1, b: a, c: c %}")
        #expect(analysis.locals.map(\.lookup.description) == ["a"])
        #expect(analysis.globals.map(\.lookup.description) == ["p", "c"])
        let followed = try follow("{% include 'p', a: 1, b: a %}{{ a }}", ["p": "{{ a }}{{ b }}"])
        #expect(followed.locals.map { "\($0.location.templateName):\($0.lookup)" } == ["test:a", "p:a", "p:b"])
        #expect(followed.globals.map { "\($0.location.templateName):\($0.lookup)" } == ["test:p", "test:a"])
    }

    @Test func includeIsNotFollowedWhereRenderingRefusesIt() throws {
        let inRender = try follow("{% render 'outer' %}", ["outer": "{% include 'inner' %}", "inner": "{{ secret }}"])
        #expect(inRender.problems.map(\.kind) == [.includeNotAllowed])
        #expect(inRender.problems.map(\.partialName) == ["inner"])
        #expect(inRender.globals.map(\.lookup.description) == ["inner"])
        let environment = Environment(
            partials: Rendering.Partials(["inner": "{{ secret }}"]), allowsInclude: false)
        let disallowed = try environment.parse("{% include 'inner' %}").analyze(followingPartials: true)
        #expect(disallowed.problems.map(\.kind) == [.includeNotAllowed])
        #expect(!disallowed.globals.map(\.lookup.description).contains("secret"))
        let viaInclude = try follow("{% include 'a' %}", ["a": "{% include 'b' %}", "b": "{{ fine }}"])
        #expect(viaInclude.problems.isEmpty)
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
        let analysis = try follow(
            "{% render 'p0' %}", partials, limits: LiquidLimits(maxPartialDepth: 3, maxRenderDuration: nil))
        #expect(analysis.globals.map(\.lookup.description) == ["v0", "v1", "v2"])
        #expect(analysis.problems.map(\.kind) == [.limitExceeded(.partialDepth)])
        #expect(analysis.problems.map(\.partialName) == ["p3"])
        #expect(analysis.problems.first?.location.templateName == "p2")
    }

    @Test func followingStopsWhenTheScoreIsSpent() throws {
        let partials = Dictionary(
            uniqueKeysWithValues: (0..<50).map { ("p\($0)", String(repeating: "{{ x }}", count: 20)) })
        let source = (0..<50).map { "{% render 'p\($0)' %}" }.joined()
        let analysis = try follow(source, partials, limits: LiquidLimits(maxRenderScore: 3_000, maxRenderDuration: nil))
        let followed = Set(analysis.variables.map(\.location.templateName))
        #expect(followed.count > 1 && followed.count < 50)
        #expect(analysis.problems.allSatisfy { $0.kind == .limitExceeded(.renderScore) })
        #expect(analysis.problems.count == 50 - followed.count)
        let generous = try follow(source, partials)
        #expect(generous.problems.isEmpty)
    }
    @Test func eachPartialFollowedIsChargedItsSource() throws {
        let partials = ["big": String(repeating: "x", count: 4_000) + "{{ y }}"]
        let source = (0..<100).map { "{% assign a\($0) = 1 %}{% include 'big' %}" }.joined()
        let analysis = try follow(
            source, partials, limits: LiquidLimits(maxRenderScore: 20_000, maxRenderDuration: nil))
        #expect(analysis.problems.map(\.kind).contains(.limitExceeded(.renderScore)))
        #expect(analysis.problems.count > 70 && analysis.problems.count < 100)
    }

    @Test func expressionsAreChargedForTheirLookupsAndFilterArguments() throws {
        let arguments = (0..<1_000).map { "v\($0)" }.joined(separator: ",")
        let partials = ["p": "{{ a | default: \(arguments) }}"]
        let source = String(repeating: "{% include 'p' %}", count: 200)
        let clock = ContinuousClock()
        let start = clock.now
        let analysis = try follow(
            source, partials, limits: LiquidLimits(maxRenderScore: 100_000, maxRenderDuration: nil))
        #expect(clock.now - start < .seconds(LimitTiming.budget))
        #expect(analysis.problems.map(\.kind).contains(.limitExceeded(.renderScore)))
        #expect(analysis.problems.count == 100)
        #expect(analysis.problems.count + analysis.omittedProblemCount > 150)
    }

    @Test func partialsAndTheirBlocksNestNoDeeperThanRenderingAllows() throws {
        let loops = String(repeating: "{% for a in b %}", count: 40)
        let ends = String(repeating: "{% endfor %}", count: 40)
        let partials = Dictionary(
            uniqueKeysWithValues: (0..<10).map { ("p\($0)", loops + "{{ v\($0) }}{% include 'p\($0 + 1)' %}" + ends) })
        let analysis = try follow("{% include 'p0' %}", partials)
        #expect(analysis.problems.map(\.kind) == [.limitExceeded(.partialDepth)])
        #expect(analysis.problems.map(\.partialName) == ["p4"])
        #expect(
            Set(analysis.globals.map(\.lookup.description)) == [
                "p0", "b", "v0", "p1", "v1", "p2", "v2", "p3", "v3", "p4",
            ])
    }

    /// A source that takes longer than the tests' deadlines to give `slow`, and has no other partial.
    private struct SlowSource: PartialSource {
        func partial(named name: String) throws -> PartialContent? {
            guard name == "slow" else {
                return nil
            }
            Thread.sleep(forTimeInterval: 2 * PartialAnalysisTests.slowDeadlineSeconds)
            return .source("")
        }
    }

    /// The deadline of an analysis that follows ``SlowSource``: 100 ms in a debug build, which the sanitizers'
    /// timing scale lengthens, so that the walk reaches the slow partial before it, even in an instrumented build
    /// that runs other tests at the same time.
    private static let slowDeadlineSeconds = LimitTiming.budget / 60

    private func followSlowly(_ source: String) throws -> TemplateAnalysis {
        let deadline = Duration.seconds(Self.slowDeadlineSeconds)
        let environment = Environment(limits: LiquidLimits(maxRenderDuration: deadline), partials: SlowSource())
        return try environment.parse(source, name: "test").analyze(followingPartials: true)
    }

    /// The clock is read when analysis starts, so a deadline already passed stops even a template too small to
    /// reach the next reading.
    @Test func analysisPastItsDeadlineStopsAtTheFirstNode() throws {
        let analysis = try follow("{% render 'p' %}", ["p": "{{ x }}"], limits: LiquidLimits(maxRenderDuration: .zero))
        #expect(analysis.problems.map(\.kind) == [.stopped(.deadline)])
        #expect(analysis.problems.first?.location.offset == 0)
        #expect(analysis.problems.first?.partialName == nil)
        #expect(analysis.globals.isEmpty)
        #expect(analysis.partials.isEmpty)
    }

    /// A partial reached after the deadline passed, before the walk read the clock again, is not followed, and the
    /// walk stops at the next node.
    @Test func aPartialReachedPastTheDeadlineIsNotFollowed() throws {
        let analysis = try followSlowly("{% render 'slow' %}{% render 'p' %}{{ last }}")
        #expect(analysis.problems.map(\.kind) == [.limitExceeded(.deadline), .stopped(.deadline)])
        #expect(analysis.problems.map(\.partialName) == ["p", nil])
        #expect(analysis.problems.last?.location.column == 36)
        #expect(analysis.globals.isEmpty)
    }

    /// A root template of 30,000 partial tags took 7 to 10 s to analyse, past the 5 s default, because only following
    /// a partial read the deadline: the walk of the template itself went on to its end.
    @Test func theWalkOfTheTemplateItselfStopsAtTheDeadline() throws {
        let source = "{% render 'slow' %}" + String(repeating: "{{ x }}", count: 100_000) + "{{ last }}"
        let analysis = try followSlowly(source)
        let problem = try #require(analysis.problems.first)
        #expect(analysis.problems.count == 1)
        #expect(problem.kind == .stopped(.deadline))
        #expect(problem.partialName == nil)
        #expect(problem.location.templateName == "test")
        // The clock is read every 1,024 points, so the walk stops within the first few hundred nodes.
        #expect(problem.location.offset < 1_000 * "{{ x }}".utf8.count)
        #expect(!analysis.globals.isEmpty)
        #expect(analysis.globals.allSatisfy { $0.lookup.description == "x" })
    }

    /// The stop is listed even when 100 problems fill the list, and it is the last.
    @Test func theStopIsListedPastTheHundredthProblem() throws {
        let missing = (0..<150).map { "{% render 'missing\($0)' %}" }.joined()
        let source = missing + "{% render 'slow' %}" + String(repeating: "{{ x }}", count: 5_000) + "{{ last }}"
        let analysis = try followSlowly(source)
        #expect(analysis.problems.count == 101)
        #expect(analysis.omittedProblemCount == 50)
        #expect(analysis.problems.dropLast().allSatisfy { $0.kind == .partialNotFound })
        let stop = try #require(analysis.problems.last)
        #expect(stop.kind == .stopped(.deadline))
        #expect(stop.partialName == nil)
        #expect(!analysis.globals.contains { $0.lookup.description == "last" })
    }

    /// A partial entered before the deadline stops at it too, where the walk has reached.
    @Test func theWalkOfAFollowedPartialStopsAtTheDeadline() throws {
        // Parsed beforehand, so that the deadline passes while the walk goes through it.
        let partial = try Environment().parse(
            "{{ first }}" + String(repeating: "{{ x }}", count: 100_000) + "{{ y }}", name: "p")
        let environment = Environment(
            limits: LiquidLimits(maxRenderDuration: .milliseconds(20)), partials: ParsedSource(template: partial))
        let source = String(repeating: "{% include 'p' %}", count: 20) + "{{ last }}"
        let analysis = try environment.parse(source).analyze(followingPartials: true)
        let stop = try #require(analysis.problems.last)
        #expect(stop.kind == .stopped(.deadline))
        #expect(stop.partialName == nil)
        #expect(stop.location.templateName == "p")
        let globals = analysis.globals.map(\.lookup.description)
        #expect(globals.contains("first"))
        #expect(!globals.contains("last"))
    }

    /// The deadline holds within milliseconds of the walk, however much of the template is left: the clock is read
    /// every 1,024 points of work.
    @Test func analysisEndsCloseToTheDeadline() throws {
        let partials = ["p": String(repeating: "{{ a }}{% if b %}{{ c.d }}{% endif %}", count: 100)]
        let source = String(repeating: "{% include 'p' %}", count: 10_000)
        let limits = LiquidLimits(maxRenderScore: .max, maxRenderDuration: .milliseconds(100))
        // Parsed before the clock starts: parsing 10,000 tags takes seconds under the thread sanitizer.
        let template = try AnalysisTesting.environment(limits: limits, partials: partials).parse(source, name: "test")
        let clock = ContinuousClock()
        let start = clock.now
        let analysis = template.analyze(followingPartials: true)
        let elapsed = clock.now - start
        #expect(analysis.problems.last?.kind == .stopped(.deadline))
        #expect(analysis.problems.last?.partialName == nil)
        #expect(elapsed < .milliseconds(100) + .seconds(LimitTiming.budget / 20), "took \(elapsed)")
    }

    /// Following partials that name many missing ones once listed 709,000 problems.
    @Test func problemsPastTheFirstHundredAreOnlyCounted() throws {
        let source = (0..<150).map { "{% render 'missing\($0)' %}" }.joined()
        let analysis = try follow(source, ["p": ""])
        #expect(analysis.problems.count == 100)
        #expect(analysis.problems.last?.partialName == "missing99")
        #expect(analysis.omittedProblemCount == 50)
        #expect(try follow("{% render 'missing' %}", ["p": ""]).omittedProblemCount == 0)
    }

    /// Following partials that each render thousands of others once listed 802,000 references.
    @Test func partialReferencesPastTheFirstTenThousandAreOnlyCounted() throws {
        let source = String(repeating: "{% render 'p' %}", count: 10_050)
        let analysis = try AnalysisTesting.analyze(source)
        #expect(analysis.partials.count == 10_000)
        #expect(analysis.omittedPartialCount == 50)
    }

    /// A partial's source is parsed only within the score, since its parsed template holds many times its size:
    /// following 2,000 partials of 1 MiB each once peaked at 1.7 GiB.
    @Test func partialsAreNotParsedPastTheScore() throws {
        // The partial does not parse, so it would be reported as failed had it been parsed.
        let invalid = "{% nosuchtag %}" + String(repeating: "x", count: 10_000)
        let analysis = try follow(
            "{% render 'p' %}", ["p": invalid], limits: LiquidLimits(maxRenderScore: 5_000, maxRenderDuration: nil))
        #expect(analysis.problems.map(\.kind) == [.limitExceeded(.renderScore)])
        let generous = try follow("{% render 'p' %}", ["p": invalid])
        #expect(generous.problems.map(\.kind) == [.partialFailed])
    }
}
