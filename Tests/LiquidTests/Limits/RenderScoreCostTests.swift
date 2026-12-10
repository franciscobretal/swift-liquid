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

    /// `size` counts a string's characters by reading all of it, and took 14 s in a release build on 1,000 calls on
    /// a 7 MB string with no limit reached.
    @Test func sizeOfAStringScoresItsBytes() throws {
        let short = try #require(Scoring.score(of: "{{ s | size }}", ["s": "abc"]))
        let long = try #require(
            Scoring.score(of: "{{ s | size }}", ["s": .string(String(repeating: "a", count: 32_000))]))
        #expect(long - short == 32_000 / 32 - 0)
        let big = LiquidValue.string(String(repeating: "a", count: 7_000_000))
        let clock = ContinuousClock()
        var error: LiquidError?
        let elapsed = clock.measure {
            error = Rendering.error("{% for i in (1..1000) %}{% assign n = s | size %}{% endfor %}", ["s": big])
        }
        #expect(error?.kind == .limitExceeded(.renderScore))
        #expect(elapsed < .seconds(LimitTiming.textBudget), "took \(elapsed)")
    }

    /// A filter that reads a collection as text writes its inspection a character at a time; calls on an array of
    /// a million elements took 0.2 s each, scored as a copy of the text, and ran 8 s before the score stopped them.
    @Test func inspectingACollectionScoresEachValueAndItsText() throws {
        let elements: LiquidValue = .array((0..<1_000).map { .int($0 % 10) })
        let score = try #require(Scoring.score(of: "{% assign t = a | split: 'x' %}", ["a": elements]))
        // 1,001 values visited, and 2,998 bytes of `[0, 1, …]` at a point per 4 bytes.
        #expect(score >= 1_001 + 2_998 / 4)
        let million = LiquidValue.array((0..<1_000_000).map { .string("v\($0 % 1000)") })
        let clock = ContinuousClock()
        var error: LiquidError?
        let elapsed = clock.measure {
            error = Rendering.error(
                "{% for i in (1..1000) %}{% assign t = a | split: 'x' %}{% endfor %}", ["a": million])
        }
        #expect(error?.kind == .limitExceeded(.renderScore))
        #expect(elapsed < .seconds(LimitTiming.textBudget), "took \(elapsed)")
    }

    /// A `cycle` without a group finds its position by the text of its literal values, hashed on every run: with
    /// 50,000 values, 100,000 runs took 88 s in a release build with no limit reached.
    @Test func aCycleScoresTheTextOfItsKey() throws {
        let short = try #require(Scoring.score(of: "{% cycle 'a', 'b' %}"))
        let values = (0..<1_000).map { "'v\($0)'" }.joined(separator: ", ")
        let long = try #require(Scoring.score(of: "{% cycle \(values) %}"))
        #expect(long - short >= values.utf8.count / 32 - 1)
        let huge = (0..<50_000).map { "'v\($0)'" }.joined(separator: ", ")
        let clock = ContinuousClock()
        var error: LiquidError?
        let elapsed = clock.measure {
            error = Rendering.error("{% for i in (1..100000) %}{% cycle \(huge) %}{% endfor %}")
        }
        #expect(error?.kind == .limitExceeded(.renderScore))
        #expect(elapsed < .seconds(LimitTiming.budget), "took \(elapsed)")
    }

    /// Every `for` loop records where it ended under the text of its variable and collection, hashed each time it
    /// starts: a loop over a 500 KB literal, started 400,000 times, took two minutes in a release build.
    @Test func aLoopScoresTheTextItIsRecordedUnder() throws {
        let literal = String(repeating: "a", count: 3_200)
        let short = try #require(Scoring.score(of: "{% for x in 'a' %}{% endfor %}"))
        let long = try #require(Scoring.score(of: "{% for x in '\(literal)' %}{% endfor %}"))
        #expect(long - short == 100)
        let huge = String(repeating: "a", count: 500_000)
        let clock = ContinuousClock()
        var error: LiquidError?
        let elapsed = clock.measure {
            error = Rendering.error("{% for i in (1..400000) %}{% for x in '\(huge)' %}{% endfor %}{% endfor %}")
        }
        #expect(error?.kind == .limitExceeded(.renderScore))
        #expect(elapsed < .seconds(LimitTiming.budget), "took \(elapsed)")
    }

    /// A name from the template is hashed whole each time it is looked up or stored. With a 500 KB name, 4,000 reads
    /// took 2.5 s in a release build, 4,000 `render` calls 28 s, and 4,000 `increment`s 2.7 s, with no limit near.
    @Test(arguments: [
        "{{ NAME }}", "{% assign NAME = 1 %}", "{% capture NAME %}{% endcapture %}", "{% increment NAME %}",
        "{% render 'NAME' %}", "{% render 'p', NAME: 1 %}", "{% include 'NAME' %}",
        "{% for NAME in (1..2) %}{% endfor %}",
    ])
    func longNamesScoreTheirText(template: String) throws {
        let partials = ["p": "", "a": "", String(repeating: "a", count: 3_200): ""]
        let short = try #require(
            Scoring.score(of: template.replacingOccurrences(of: "NAME", with: "a"), partials: partials))
        let long = try #require(
            Scoring.score(
                of: template.replacingOccurrences(of: "NAME", with: String(repeating: "a", count: 3_200)),
                partials: partials))
        #expect(long - short >= 100)
        let huge = String(repeating: "a", count: 500_000)
        let environment = Rendering.environment(partials: ["p": "", huge: ""])
        let source =
            "{% for i in (1..400000) %}" + template.replacingOccurrences(of: "NAME", with: huge) + "{% endfor %}"
        let clock = ContinuousClock()
        var error: LiquidError?
        let elapsed = clock.measure { error = Rendering.error(source, in: environment) }
        #expect(error?.kind == .limitExceeded(.renderScore))
        #expect(elapsed < .seconds(LimitTiming.textBudget), "took \(elapsed)")
    }
}
