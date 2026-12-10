import Liquid
import LiquidTestSupport
import Testing

/// Work whose time grows with something a node's single point does not see is scored in proportion to it, so the
/// default score bounds a render's time whatever the template does.
@Suite("Render score costs")
struct RenderScoreCostTests {
    private func nestedLoops(_ count: Int, around inner: String) -> String {
        String(repeating: "{% for a in (1..1) %}", count: count) + inner
            + String(repeating: "{% endfor %}", count: count)
    }

    @Test func aReadScoresEachScopeItSearchesPastTheFirstTwo() throws {
        for depth in [1, 2, 20, 90] {
            let deep = try #require(Scoring.score(of: nestedLoops(depth, around: "{{ x }}")))
            let near = try #require(Scoring.score(of: nestedLoops(depth, around: "{{ a }}")))
            // The template's scope and one per loop: `x` is searched for in all of them, `a` in the innermost.
            #expect(deep - near == max(0, depth + 1 - 2), "at depth \(depth)")
        }
    }

    @Test func aReadFoundInAnOuterScopeScoresTheScopesItPassed() throws {
        let outer = try #require(Scoring.score(of: "{% assign x = 1 %}" + nestedLoops(10, around: "{{ x }}")))
        let inner = try #require(Scoring.score(of: "{% assign x = 1 %}" + nestedLoops(10, around: "{{ a }}")))
        // `x` is found in the template's scope after passing the ten loops' scopes.
        #expect(outer - inner == 10 - 2)
    }

    @Test(arguments: ["render", "include"])
    func enteringAPartialScoresSixteenPointsEachTime(tag: String) throws {
        let partials = ["p": "x"]
        let once = try #require(Scoring.score(of: "{% \(tag) 'p' %}", partials: partials))
        let twice = try #require(Scoring.score(of: "{% \(tag) 'p' %}{% \(tag) 'p' %}", partials: partials))
        let text = try #require(Scoring.score(of: "x"))
        // The second time: its tag, the entry, and the partial's text; it is parsed only the first time.
        #expect(twice - once == 1 + 16 + text)
    }

    /// A graph of tiny partials, each rendering the next many times, once took seconds of CPU before the default
    /// score stopped it. It fails with the score, at the default limits, in a fraction of a second.
    @Test(arguments: ["render", "include"], [2, 10])
    func partialFanOutStopsAtTheDefaultScoreQuickly(tag: String, fanOut: Int) {
        var partials: [String: String] = [:]
        for level in 0..<30 {
            partials["p\(level)"] = String(repeating: "{% \(tag) 'p\(level + 1)' %}", count: fanOut)
        }
        partials["p30"] = "x"
        let clock = ContinuousClock()
        var error: LiquidError?
        let elapsed = clock.measure {
            error = Rendering.error("{% \(tag) 'p0' %}", in: Rendering.environment(partials: partials))
        }
        #expect(error?.kind == .limitExceeded(.renderScore))
        #expect(elapsed < .seconds(LimitTiming.budget), "took \(elapsed)")
    }

    /// Reads deep inside nested loops once searched a hundred scopes for one point each.
    @Test func deepReadsInALongLoopStopAtTheDefaultScoreQuickly() {
        let source = nestedLoops(98, around: "{% for i in (1..1000000) %}{{ missing }}{% endfor %}")
        let clock = ContinuousClock()
        var error: LiquidError?
        let elapsed = clock.measure { error = Rendering.error(source) }
        #expect(error?.kind == .limitExceeded(.renderScore))
        #expect(elapsed < .seconds(LimitTiming.budget), "took \(elapsed)")
    }
}
