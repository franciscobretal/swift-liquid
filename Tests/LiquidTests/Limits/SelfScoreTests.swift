import Liquid
import LiquidTestSupport
import Testing

/// A key read through `self` is a variable read, scored as one, and bounded as one.
@Suite("Self scoring")
struct SelfScoreTests {
    /// A tenth of the default render score and no deadline, so that a debug build under load stops at the score.
    private static let tenthOfTheScore = LiquidLimits(maxRenderScore: 1_000_000, maxRenderDuration: nil)

    private func nestedLoops(_ count: Int, around inner: String) -> String {
        String(repeating: "{% for a in (1..1) %}", count: count) + inner
            + String(repeating: "{% endfor %}", count: count)
    }

    private func score(_ source: String, partials: [String: String] = [:]) throws -> Int {
        try #require(Scoring.score(of: source, partials: partials))
    }

    @Test func aKeyScoresTheVariableReadPlusAStepAndADropRead() throws {
        let throughSelf = try score("{% assign x = 1 %}{{ self.x }}")
        let direct = try score("{% assign x = 1 %}{{ x }}")
        #expect(throughSelf - direct == 2)
    }

    @Test func aKeyScoresTheScopesItSearchesPastTheFirstTwo() throws {
        for depth in [1, 2, 20, 90] {
            let deep = try score(nestedLoops(depth, around: "{{ self.x }}"))
            let near = try score(nestedLoops(depth, around: "{{ self.a }}"))
            #expect(deep - near == max(0, depth + 1 - 2), "at depth \(depth)")
        }
    }

    @Test func aFilterReadingSelfScoresTheScopesItSearchesPastTheFirstTwo() throws {
        let deep = try score(nestedLoops(90, around: "{{ self | map: 'x' }}"))
        let near = try score(nestedLoops(90, around: "{{ self | map: 'a' }}"))
        #expect(deep - near == 90 + 1 - 2)
    }

    @Test func aKeyReadThroughAnOuterSelfScoresEachPartialSetAsideItSearches() throws {
        for depth in [1, 5, 20] {
            var partials: [String: String] = [:]
            for level in 1..<depth {
                partials["p\(level)"] = "{% assign s = self %}{% render 'p\(level + 1)', o: o %}"
            }
            func last(_ read: String) -> [String: String] {
                partials.merging(["p\(depth)": "{% assign s = self %}{{ \(read) }}"]) { $1 }
            }
            let source = "{% assign x = 1 %}{% render 'p1', o: self %}"
            let outer = try score(source, partials: last("o.x"))
            let current = try score(source, partials: last("s.x"))
            #expect(outer - current == depth, "at depth \(depth)")
            let outerByFilter = try score(source, partials: last("o | map: 'x'"))
            let currentByFilter = try score(source, partials: last("s | map: 'x'"))
            #expect(outerByFilter - currentByFilter == depth, "a filter at depth \(depth)")
        }
    }

    @Test func readsThroughSelfInALoopStopAtTheScore() {
        let key = LiquidValue.string(String(repeating: "k", count: 100_000))
        for read in ["{{ self[k] }}", "{{ self | map: k | size }}", "{% assign s = self %}{{ s[k] }}"] {
            let source = "{% for i in (1..1000000) %}\(read){% endfor %}"
            let error = Rendering.error(source, ["k": key], in: Rendering.environment(limits: Self.tenthOfTheScore))
            #expect(error?.kind == .limitExceeded(.renderScore), "\(read)")
        }
    }

    /// Every step of a path is scored before the path is read, so a long chain stops at the score even though its
    /// second step, `self` read from a `self` object, already reads nothing.
    @Test func aLongPathThroughSelfStopsAtTheScore() {
        let steps = String(repeating: ".self", count: 10_000)
        let error = Rendering.error(
            "{% for i in (1..1000000) %}{{ self\(steps).i }}{% endfor %}",
            in: Rendering.environment(limits: Self.tenthOfTheScore))
        #expect(error?.kind == .limitExceeded(.renderScore))
    }

    @Test func passingSelfIntoPartialsStopsAtThePartialDepth() {
        let partials = ["p": "{{ o.x }}{% render 'p', o: self %}"]
        let error = Rendering.error(
            "{% assign x = 1 %}{% render 'p', o: self %}",
            in: Rendering.environment(partials: partials))
        #expect(error?.kind == .limitExceeded(.partialDepth))
    }
}
