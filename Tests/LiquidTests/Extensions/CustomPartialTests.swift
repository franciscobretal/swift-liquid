import Foundation
import Liquid
import LiquidTestSupport
import Testing

/// A partial source that counts how often it is asked.
private final class CountingPartials: PartialSource, @unchecked Sendable {
    private let partials: [String: String]
    private let lock = NSLock()
    private var count = 0

    init(_ partials: [String: String]) {
        self.partials = partials
    }

    func partial(named name: String) throws -> PartialContent? {
        lock.withLock { count += 1 }
        return partials[name].map(PartialContent.source)
    }

    var requests: Int {
        lock.withLock { count }
    }
}

/// Partials rendered by custom tags through ``RenderContext/renderPartial(named:with:)``: isolated and counted as
/// `render` partials are.
@Suite("Partials from custom tags")
struct CustomPartialTests {
    private func render(
        _ source: String, _ globals: [String: LiquidValue] = [:], partials: [String: String],
        limits: LiquidLimits = .untimed, escaping: OutputEscaping = .none
    ) throws -> String {
        let environment = try ExtensionTesting.environment(escaping: escaping, limits: limits, partials: partials)
        return try ExtensionTesting.render(source, globals, in: environment)
    }

    private func failure(
        _ source: String, _ globals: [String: LiquidValue] = [:], partials: [String: String],
        limits: LiquidLimits = .untimed
    ) throws -> LiquidError? {
        let environment = try ExtensionTesting.environment(limits: limits, partials: partials)
        return thrownLiquidError { try ExtensionTesting.render(source, globals, in: environment) }
    }

    // MARK: Rendering

    @Test func rendersThePartialWithItsVariables() throws {
        let output = try render(
            "<{% component 'card', title: product.title, size: 2 %}>", ["product": ["title": "Hat"]],
            partials: ["card": "{{ title }}/{{ size }}"])
        #expect(output == "<Hat/2>")
    }

    @Test func aComputedNameIsRendered() throws {
        let output = try render(
            "{% component handle %}", ["handle": "cards/small"], partials: ["cards/small": "small"])
        #expect(output == "small")
    }

    @Test func aBlockPassesItsCapturedBody() throws {
        let output = try render(
            "{% layout 'frame' %}<b>{{ page.title }}</b>{% endlayout %}", ["page": ["title": "About"]],
            partials: ["frame": "[{{ content }}]"])
        #expect(output == "[<b>About</b>]")
    }

    @Test func capturedBodyStaysSafeUnderEscaping() throws {
        let output = try render(
            "{% layout 'frame' %}<b>{{ page.title }}</b>{% endlayout %}", ["page": ["title": "<i>"]],
            partials: ["frame": "[{{ content }}]"], escaping: .html)
        #expect(output == "[<b>&lt;i&gt;</b>]")
    }

    @Test func theScopeHoldsOnlyTheVariablesAndTheGlobals() throws {
        let output = try render(
            "{% assign local = 'L' %}{% for item in (1..1) %}{% component 'p' %}{% endfor %}", ["site": "S"],
            partials: ["p": "[{{ local }}|{{ item }}|{{ site }}|{{ forloop.index }}]"])
        #expect(output == "[||S|]")
    }

    @Test func variablesHideGlobalsOfTheSameName() throws {
        let output = try render(
            "{% component 'p', site: 'mine' %}{{ site }}", ["site": "S"], partials: ["p": "{{ site }}-"])
        #expect(output == "mine-S")
    }

    @Test func assignmentsAndCountersStayInside() throws {
        let output = try render(
            "{% increment c %}{% component 'p' %}{% increment c %}{{ x }}",
            partials: ["p": "{% assign x = 'set' %}{% increment c %}{{ x }}"])
        #expect(output == "00set1")
    }

    @Test func registersAreReadButNotChanged() throws {
        let output = try render("{% tally %}{% component 'p' %}{% tally %}", partials: ["p": "{% tally %}"])
        #expect(output == "122")
    }

    @Test func includeIsNotAllowedInside() throws {
        let error = try failure("{% component 'p' %}", partials: ["p": "{% include 'q' %}", "q": "q"])
        #expect(error?.message == "include usage is not allowed in this context")
        #expect(error?.location?.templateName == "p")
    }

    @Test func breakInsideEndsOnlyThePartial() throws {
        let output = try render(
            "{% for i in (1..3) %}{% component 'p' %}{{ i }}{% endfor %}", partials: ["p": "a{% break %}b"])
        #expect(output == "a1a2a3")
    }

    @Test func nothingRendersWhileAnInterruptIsSet() throws {
        let output = try render(
            "{% for i in (1..3) %}{% layout 'frame' %}{% if i == 2 %}{% break %}{% endif %}{{ i }}{% endlayout %}"
                + "{% endfor %}",
            partials: ["frame": "[{{ content }}]"])
        #expect(output == "[1]")
    }

    @Test func aPartialRendersItself() throws {
        let output = try render(
            "{% component 'countdown', n: 3 %}",
            partials: [
                "countdown":
                    "{{ n }}{% if n > 0 %}{% assign m = n | minus: 1 %}{% component 'countdown', n: m %}{% endif %}"
            ])
        #expect(output == "3210")
    }

    // MARK: The partial cache

    @Test func eachNameIsLoadedOncePerRenderWhicheverTagNamesIt() throws {
        let source = CountingPartials(["card": "c"])
        let environment = try Environment(tags: ExtensionTesting.tags, partials: source)
        let template = try environment.parse("{% component 'card' %}{% render 'card' %}{% component 'card' %}")
        #expect(try template.render() == "ccc")
        #expect(source.requests == 1)
        #expect(try template.render() == "ccc")
        #expect(source.requests == 2)
    }

    // MARK: Errors

    @Test func aMissingPartialFailsAtTheTag() throws {
        let error = try failure("a\n  {% component 'nope' %}", partials: [:])
        #expect(error?.kind == .render)
        #expect(error?.message == "Could not find partial 'nope'")
        #expect(error?.location?.templateName == "test")
        #expect(error?.location?.line == 2)
        #expect(error?.location?.column == 3)
    }

    @Test func withoutAPartialSourceTheTagFails() throws {
        let environment = try Environment(tags: ExtensionTesting.tags)
        let error = thrownLiquidError { try environment.parse("{% component 'card' %}").render() }
        #expect(error?.message == "Could not find partial 'card': the environment has no partial source")
        #expect(error?.location?.column == 1)
    }

    @Test func errorsInsideAreLocatedInThePartial() throws {
        let error = try failure("{% component 'p' %}", partials: ["p": "x\n{{ 1 | divided_by: 0 }}"])
        #expect(error?.message == "divided by 0")
        #expect(error?.location?.templateName == "p")
        #expect(error?.location?.line == 2)
        let syntax = try failure("{% component 'p' %}", partials: ["p": "{% if %}"])
        #expect(syntax?.kind == .syntax)
        #expect(syntax?.location?.templateName == "p")
    }

    @Test func theTemplateContinuesInItsOwnLocationsAfterThePartial() throws {
        let error = try failure("{% component 'p' %}\n{{ 1 | divided_by: 0 }}", partials: ["p": "ok"])
        #expect(error?.location?.templateName == "test")
        #expect(error?.location?.line == 2)
    }

    @Test func theFirstErrorFailsTheRenderEvenIfTheNodeCatchesIt() throws {
        let error = try failure("{% hostile partial %}", partials: [:])
        #expect(error?.message == "Could not find partial 'missing'")
    }

    // MARK: Limits

    @Test func partialDepth() throws {
        let partials = ["p": "{% component 'p' %}"]
        let error = try failure(
            "{% component 'p' %}", partials: partials, limits: LiquidLimits(maxPartialDepth: 3, maxRenderDuration: nil))
        #expect(error?.kind == .limitExceeded(.partialDepth))
        #expect(error?.message == "Partials nest more than the limit of 3 levels")
        let fits = ["a": "{% component 'b' %}", "b": "{% component 'c' %}", "c": "c"]
        let limits = LiquidLimits(maxPartialDepth: 3, maxRenderDuration: nil)
        #expect(try render("{% component 'a' %}", partials: fits, limits: limits) == "c")
    }

    @Test func partialDepthCountsRenderAndCustomPartialsTogether() throws {
        let partials = ["a": "{% render 'b' %}", "b": "{% component 'c' %}", "c": "{% render 'd' %}", "d": "d"]
        let limits = LiquidLimits(maxPartialDepth: 3, maxRenderDuration: nil)
        #expect(
            try failure("{% component 'a' %}", partials: partials, limits: limits)?.kind
                == .limitExceeded(.partialDepth))
        #expect(try render("{% render 'b' %}", partials: partials, limits: limits) == "d")
    }

    /// A chain of partials rendered by custom tags reaches the default partial depth, as a chain of `render` does.
    @Test func aChainReachesTheDefaultPartialDepth() throws {
        let limit = LiquidLimits.default.maxPartialDepth
        let limits = LiquidLimits(maxRenderDuration: nil)
        var partials = (0..<limit).reduce(into: [:]) { $0["p\($1)"] = "{% component 'p\($1 + 1)' %}" }
        partials["p\(limit - 1)"] = "end"
        #expect(try render("{% component 'p0' %}", partials: partials, limits: limits) == "end")
        partials["p\(limit - 1)"] = "{% component 'p\(limit)' %}"
        partials["p\(limit)"] = "end"
        let error = try failure("{% component 'p0' %}", partials: partials, limits: limits)
        #expect(error?.kind == .limitExceeded(.partialDepth))
        #expect(error?.message == "Partials nest more than the limit of \(limit) levels")
        #expect(error?.location?.templateName == "p\(limit - 1)")
    }

    @Test func nestingCountsAsRenderDoes() throws {
        let limits = LiquidLimits(maxPartialDepth: 1_000, maxRenderDuration: nil)
        func chain(_ tag: String) -> [String: String] {
            (0..<100).reduce(into: [:]) { $0["p\($1)"] = "{% \(tag) 'p\($1 + 1)' %}" }
        }
        let byRender = try failure("{% render 'p0' %}", partials: chain("render"), limits: limits)
        let byComponent = try failure("{% component 'p0' %}", partials: chain("component"), limits: limits)
        #expect(byRender?.message.hasPrefix("Nesting too deep") == true)
        #expect(byComponent?.message.hasPrefix("Nesting too deep") == true)
        #expect(byComponent?.kind == .limitExceeded(.partialDepth))
        #expect(byComponent?.location?.templateName == byRender?.location?.templateName)
    }

    @Test func renderScoreChargesAtLeastWhatRenderDoes() throws {
        let partials = ["card": "{{ title }}"]
        let custom = try #require(score(of: "{% component 'card', title: 'x' %}", partials: partials))
        let standard = try #require(score(of: "{% render 'card', title: 'x' %}", partials: partials))
        #expect(custom >= standard)
        #expect(custom <= standard + 4)
        let manyCalls = "{% for i in (1..1000) %}{% component 'card' %}{% endfor %}"
        let limits = LiquidLimits(maxRenderScore: 10_000, maxRenderDuration: nil)
        #expect(try failure(manyCalls, partials: partials, limits: limits)?.kind == .limitExceeded(.renderScore))
    }

    @Test func eachVariableNameIsScored() throws {
        let partials = ["card": ""]
        let short = try #require(score(of: "{% component 'card', a: 1 %}", partials: partials))
        let long = try #require(
            score(of: "{% component 'card', \(String(repeating: "a", count: 320)): 1 %}", partials: partials))
        #expect(long > short + 10)
    }

    @Test func outputBytes() throws {
        let limits = LiquidLimits(maxOutputBytes: 4, maxRenderDuration: nil)
        #expect(try render("{% component 'p' %}", partials: ["p": "1234"], limits: limits) == "1234")
        let error = try failure("{% component 'p' %}", partials: ["p": "12345"], limits: limits)
        #expect(error?.kind == .limitExceeded(.outputBytes))
        #expect(error?.location?.templateName == "p")
    }

    @Test func partialSourceIsParsedWithinTheRendersLimits() throws {
        let limits = LiquidLimits(maxSourceBytes: 8, maxRenderDuration: nil)
        let error = try failure("{% component 'p' %}", partials: ["p": "123456789"], limits: limits)
        #expect(error?.kind == .limitExceeded(.sourceBytes))
    }

    @Test func loopIterationsInsideCount() throws {
        let limits = LiquidLimits(maxLoopIterations: 5, maxRenderDuration: nil)
        let source = "{% for i in (1..3) %}{% component 'p' %}{% endfor %}"
        let error = try failure(source, partials: ["p": "{% for j in (1..3) %}{% endfor %}"], limits: limits)
        #expect(error?.kind == .limitExceeded(.loopIterations))
    }

    @Test func deadlineIsCheckedAfterThePartialSource() throws {
        let environment = try ExtensionTesting.environment(partials: ["p": "x"])
        let template = try environment.parse("{% component 'p' %}")
        let options = RenderOptions(deadline: .now - .seconds(1))
        let error = thrownLiquidError { try template.render(options: options) }
        #expect(error?.kind == .limitExceeded(.deadline))
        #expect(error?.location?.templateName == "")
    }

    /// The smallest render score limit `source` renders within.
    private func score(of source: String, partials: [String: String]) -> Int? {
        func renders(within score: Int) -> Bool {
            let limits = LiquidLimits(maxRenderScore: score, maxRenderDuration: nil)
            return (try? render(source, partials: partials, limits: limits)) != nil
        }
        var (low, high) = (0, 1 << 16)
        guard renders(within: high) else {
            return nil
        }
        while high - low > 1 {
            let middle = (low + high) / 2
            if renders(within: middle) {
                high = middle
            } else {
                low = middle
            }
        }
        return high
    }
}
