import Liquid
import LiquidTestSupport
import Testing

/// A drop that answers every key with what it was built with.
private final class EchoDrop: LiquidDrop {
    let answer: LiquidValue
    let elements: [LiquidValue]?

    init(_ answer: LiquidValue, elements: [LiquidValue]? = nil) {
        self.answer = answer
        self.elements = elements
    }

    func value(for key: String) -> LiquidValue? {
        answer
    }

    var liquidSize: Int? {
        elements?.count
    }

    var liquidElements: [LiquidValue]? {
        elements
    }
}

/// A drop whose plain value contains itself.
private final class SelfDrop: LiquidDrop {
    func value(for key: String) -> LiquidValue? {
        nil
    }

    func toLiquid() -> LiquidValue? {
        .array([.array([.drop(AnyLiquidDrop(self))])])
    }
}

/// A drop that counts the keys it is asked for. A render reads it from one thread at a time.
private final class CountingDrop: LiquidDrop, @unchecked Sendable {
    private(set) var reads = 0

    func value(for key: String) -> LiquidValue? {
        reads += 1
        return .int(reads)
    }
}

/// Drops are host code that templates call: what they return is bounded like any other value, and each call counts.
@Suite("Drop limits")
struct DropLimitTests {
    private func render(_ source: String, _ globals: [String: LiquidValue], limits: LiquidLimits = .default) throws
        -> String
    {
        try Rendering.render(source, globals, in: Rendering.environment(limits: limits))
    }

    private func error(_ source: String, _ globals: [String: LiquidValue], limits: LiquidLimits) -> LiquidError? {
        Rendering.error(source, globals, in: Rendering.environment(limits: limits))
    }

    @Test func everyDropCallCountsTowardsTheRenderScore() throws {
        let source = "{{ d.a }}{{ d.b }}{{ d.c }}"
        let object: LiquidValue = ["a": 1, "b": 2, "c": 3]
        let drop = LiquidValue.drop(AnyLiquidDrop(EchoDrop(1)))
        #expect(try render(source, ["d": drop], limits: .untimed) == "111")
        let objectScore = try #require(Scoring.score(of: source, ["d": object]))
        let dropScore = try #require(Scoring.score(of: source, ["d": drop]))
        #expect(dropScore == objectScore + 3)
    }

    @Test(arguments: ["map: 'a'", "where: 'a'", "sort: 'a'", "sum: 'a'", "uniq: 'a'"])
    func aFilterReadingManyDropsStopsAtTheScoreAsItReads(filter: String) {
        let drop = CountingDrop()
        let items = LiquidValue.array(Array(repeating: .drop(AnyLiquidDrop(drop)), count: 100_000))
        let error = self.error(
            "{{ items | \(filter) | size }}", ["items": items],
            limits: LiquidLimits(maxRenderScore: 1_000, maxRenderDuration: nil))
        #expect(error?.kind == .limitExceeded(.renderScore))
        #expect(drop.reads <= 1_000)
    }

    @Test func aFilterReadingManyDropsStopsAtTheDeadlineAsItReads() throws {
        let drop = CountingDrop()
        let items = LiquidValue.array(Array(repeating: .drop(AnyLiquidDrop(drop)), count: 100_000))
        let template = try Rendering.environment().parse("{{ items | map: 'a' | size }}")
        let options = RenderOptions(deadline: .now - .seconds(1))
        let error = thrownLiquidError { try template.render(["items": items], options: options) }
        #expect(error?.kind == .limitExceeded(.deadline))
        #expect(drop.reads <= 2_048)
    }

    @Test func dropReadsInAFilterAddToTheScore() throws {
        let items = LiquidValue.array(Array(repeating: .drop(AnyLiquidDrop(CountingDrop())), count: 50))
        let source = "{{ items | map: 'a' | size }}"
        let objects = LiquidValue.array(Array(repeating: ["a": 1], count: 50))
        #expect(try render(source, ["items": items], limits: .untimed) == "50")
        let objectScore = try #require(Scoring.score(of: source, ["items": objects]))
        let dropScore = try #require(Scoring.score(of: source, ["items": items]))
        #expect(dropScore == objectScore + 50)
    }

    @Test func aHugeStringFromADropStopsAtTheOutputLimit() {
        let drop = LiquidValue.drop(AnyLiquidDrop(EchoDrop(.string(String(repeating: "x", count: 1_000)))))
        let limits = LiquidLimits(maxOutputBytes: 100, maxRenderDuration: nil)
        #expect(error("{{ d.text }}", ["d": drop], limits: limits)?.kind == .limitExceeded(.outputBytes))
        let assign = error(
            "{% assign t = d.text %}", ["d": drop], limits: LiquidLimits(maxAssignBytes: 100, maxRenderDuration: nil))
        #expect(assign?.kind == .limitExceeded(.assignBytes))
    }

    @Test func aDropsElementsAreBoundedByTheLoopLimit() {
        let drop = LiquidValue.drop(AnyLiquidDrop(EchoDrop(.null, elements: Array(repeating: 1, count: 1_000))))
        let limits = LiquidLimits(maxLoopIterations: 100, maxRenderDuration: nil)
        #expect(
            error("{% for x in d %}{% endfor %}", ["d": drop], limits: limits)?.kind == .limitExceeded(.loopIterations))
    }

    @Test func aDropThatContainsItselfFailsInsteadOfRecursing() {
        let drop = LiquidValue.drop(AnyLiquidDrop(SelfDrop()))
        #expect(error("{{ d }}", ["d": drop], limits: .default)?.kind == .render)
        let deep = LiquidValue.drop(AnyLiquidDrop(EchoDrop(drop)))
        #expect(error("{{ d.a.b }}{{ d.a }}", ["d": deep], limits: .default)?.kind == .render)
    }
}
