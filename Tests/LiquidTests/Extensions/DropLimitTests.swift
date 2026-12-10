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
        let limits = LiquidLimits(maxRenderScore: 5)
        #expect(try render(source, ["d": object], limits: limits) == "123")
        #expect(error(source, ["d": drop], limits: limits)?.kind == .limitExceeded(.renderScore))
        #expect(try render(source, ["d": drop], limits: LiquidLimits(maxRenderScore: 6)) == "111")
    }

    @Test func aHugeStringFromADropStopsAtTheOutputLimit() {
        let drop = LiquidValue.drop(AnyLiquidDrop(EchoDrop(.string(String(repeating: "x", count: 1_000)))))
        let limits = LiquidLimits(maxOutputBytes: 100)
        #expect(error("{{ d.text }}", ["d": drop], limits: limits)?.kind == .limitExceeded(.outputBytes))
        let assign = error("{% assign t = d.text %}", ["d": drop], limits: LiquidLimits(maxAssignBytes: 100))
        #expect(assign?.kind == .limitExceeded(.assignBytes))
    }

    @Test func aDropsElementsAreBoundedByTheLoopLimit() {
        let drop = LiquidValue.drop(AnyLiquidDrop(EchoDrop(.null, elements: Array(repeating: 1, count: 1_000))))
        let limits = LiquidLimits(maxLoopIterations: 100)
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
