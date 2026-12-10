import Foundation
import Liquid
import LiquidTestSupport
import Testing

/// A drop whose plain value holds the drop itself: walking it naively never ends.
private final class SelfDrop: LiquidDrop, @unchecked Sendable {
    let shape: Int

    init(shape: Int) {
        self.shape = shape
    }

    func value(for key: String) -> LiquidValue? {
        key == "name" ? "self" : nil
    }

    func toLiquid() -> LiquidValue? {
        let me = LiquidValue.drop(AnyLiquidDrop(self))
        switch shape {
        case 0: return .object(["parent": me, "child": me])
        case 1: return .array([me, me])
        default: return me
        }
    }
}

/// Templates and data built to crash a render, or to make it work without bound: each ends with a result or a
/// located error, within the limits.
@Suite("Rendering hostile templates and data")
struct HostileRenderingTests {
    private func drop(_ shape: Int) -> LiquidValue {
        .drop(AnyLiquidDrop(SelfDrop(shape: shape)))
    }

    @Test(arguments: [
        "{% for i in (9223372036854775807..9223372036854775807) offset: 1 %}x{% endfor %}",
        "{% tablerow i in (9223372036854775807..9223372036854775807) offset: 1 %}x{% endtablerow %}",
        "{% for i in (1..9223372036854775807) offset: 9223372036854775807 %}x{% endfor %}",
        "{% for i in (9223372036854775807..9223372036854775807) limit: 1 %}{% endfor %}{% for i in (9223372036854775807..9223372036854775807) offset: continue %}x{% endfor %}",
        "{% for i in (-9223372036854775808..9223372036854775807) offset: 9223372036854775806 %}{{ i }}{% endfor %}",
        "{% for i in (9223372036854775806..9223372036854775807) reversed %}{{ i }}{% endfor %}",
    ])
    func rangesAtTheEdgesOfIntDoNotTrap(source: String) {
        #expect(throws: Never.self) { try Rendering.render(source) }
    }

    @Test func extremeRangesRenderTheirLastIntegers() throws {
        let source = "{% for i in (9223372036854775806..9223372036854775807) %}{{ i }},{% endfor %}"
        #expect(try Rendering.render(source) == "9223372036854775806,9223372036854775807,")
    }

    @Test func theMostNegativeUTCOffsetIsRejected() {
        let error = thrownLiquidError {
            try Environment().parse("x").render(options: RenderOptions(utcOffset: Int.min))
        }
        #expect(error?.kind == .argument)
    }

    @Test(arguments: 0..<3)
    func dropsThatContainThemselvesEnd(shape: Int) {
        let globals = ["n": drop(shape), "m": drop(shape)]
        for source in [
            "{{ n }}", "{% if n == m %}{% endif %}", "{% if 'x' contains n %}{% endif %}", "{{ n.parent.child.name }}",
            "{% for x in n %}{% endfor %}", "{% cycle n: 'a' %}", "{% case n %}{% when m %}{% endcase %}",
            "{% if n contains m %}{% endif %}",
        ] {
            let outcome = Result { try Rendering.render(source, globals) }
            if case .failure(let error) = outcome {
                #expect(error is LiquidError, "\(source)")
            }
        }
    }

    @Test func writingADropThatContainsItselfFails() throws {
        let error = try #require(Rendering.error("ab{{ n }}", ["n": drop(0)]))
        #expect(error.kind == .render)
        #expect(error.message == "The value nests more than 64 levels")
        #expect(error.location?.column == 3)
        #expect(Rendering.error("{{ n }}", ["n": drop(1)])?.message == "The value nests more than 64 levels")
        #expect(try Rendering.render("{{ n }}|{{ n.name }}", ["n": drop(2)]) == "|self")
    }

    @Test func wideValuesAreChargedAndStopAtTheOutputLimit() throws {
        let wide = LiquidValue.object(LiquidObject((0..<10_000).map { ("key\($0)", .string("value")) }))
        let small = Rendering.environment(limits: LiquidLimits(maxOutputBytes: 1_000, maxRenderDuration: nil))
        #expect(Rendering.error("{{ o }}", ["o": wide], in: small)?.kind == .limitExceeded(.outputBytes))
        let scored = Rendering.environment(limits: LiquidLimits(maxRenderScore: 500, maxRenderDuration: nil))
        #expect(Rendering.error("{{ o }}", ["o": wide], in: scored)?.kind == .limitExceeded(.renderScore))
        let array = LiquidValue.array(Array(repeating: .null, count: 10_000))
        #expect(Rendering.error("{{ a }}", ["a": array], in: scored)?.kind == .limitExceeded(.renderScore))
    }

    @Test func workOnLongStringsIsChargedPerKiB() {
        let long = LiquidValue.string(String(repeating: "a", count: 1_024 * 1_024))
        let limits = LiquidLimits(maxRenderScore: 5_000, maxRenderDuration: nil)
        let environment = Rendering.environment(limits: limits)
        let chain =
            "{% if " + Array(repeating: "s contains 'b'", count: 10).joined(separator: " or ") + " %}{% endif %}"
        #expect(Rendering.error(chain, ["s": long], in: environment)?.kind == .limitExceeded(.renderScore))
        let sizes = String(repeating: "{{ s.size }}", count: 10)
        #expect(Rendering.error(sizes, ["s": long], in: environment)?.kind == .limitExceeded(.renderScore))
        let equals = String(repeating: "{% if s == t %}{% endif %}", count: 10)
        #expect(Rendering.error(equals, ["s": long, "t": long], in: environment)?.kind == .limitExceeded(.renderScore))
        let order = String(repeating: "{% if s < t %}{% endif %}", count: 10)
        #expect(Rendering.error(order, ["s": long, "t": long], in: environment)?.kind == .limitExceeded(.renderScore))
        let writes = String(repeating: "{{ s }}", count: 10)
        #expect(Rendering.error(writes, ["s": long], in: environment)?.kind == .limitExceeded(.renderScore))
    }

    @Test func textWorkIsChargedPerThirtyTwoBytesOfBothSides() throws {
        let long = LiquidValue.string(String(repeating: "a", count: 64 * 1_024))
        let environment = Rendering.environment(limits: LiquidLimits(maxRenderScore: 1_500, maxRenderDuration: nil))
        #expect(
            Rendering.error("{% if s == t %}{% endif %}", ["s": long, "t": long], in: environment)?.kind
                == .limitExceeded(.renderScore))
        #expect(
            Rendering.error("{% if 'ab' contains t %}{% endif %}", ["t": long], in: environment)?.kind
                == .limitExceeded(.renderScore))
        #expect(Rendering.error("{{ t.size }}", ["t": long], in: environment)?.kind == .limitExceeded(.renderScore))
        let short = LiquidValue.string(String(repeating: "a", count: 32 * 1_024))
        #expect(try Rendering.render("{{ t.size }}", ["t": short], in: environment) == "32768")
        let other = LiquidValue.string(String(repeating: "a", count: 64 * 1_024 + 1))
        #expect(try Rendering.render("{% if s == t %}{% endif %}", ["s": long, "t": other], in: environment) == "")
    }

    @Test func manyWhenValuesAndFilterCallsCount() {
        let environment = Rendering.environment(
            limits: LiquidLimits(maxRenderScore: 100, maxRenderDuration: nil),
            filters: [Filter(name: "same") { input, _ in input }])
        let whens = "{% case 0 %}{% when " + (1...200).map(String.init).joined(separator: ", ") + " %}{% endcase %}"
        #expect(Rendering.error(whens, in: environment)?.kind == .limitExceeded(.renderScore))
        let filters = "{{ 1" + String(repeating: " | same", count: 200) + " }}"
        #expect(Rendering.error(filters, in: environment)?.kind == .limitExceeded(.renderScore))
    }

    @Test func theDeadlineIsCheckedAsExpensiveWorkCrossesEachInterval() {
        let long = LiquidValue.string(String(repeating: "a", count: 4 * 1_024 * 1_024))
        let chain =
            "{% if " + Array(repeating: "s contains 'b'", count: 50).joined(separator: " or ") + " %}{% endif %}"
        let past = RenderOptions(deadline: .now - .seconds(1))
        #expect(Rendering.error(chain, ["s": long], options: past)?.kind == .limitExceeded(.deadline))
        let loopStart = "{% for i in (1..2) %}{% endfor %}"
        #expect(Rendering.error(loopStart, options: past)?.kind == .limitExceeded(.deadline))
        let environment = Rendering.environment(partials: ["p": "x"])
        #expect(Rendering.error("{% render 'p' %}", in: environment, options: past)?.kind == .limitExceeded(.deadline))
    }

    @Test func aPartialSourceThatTakesTooLongEndsTheRender() {
        struct SlowSource: PartialSource {
            func partial(named name: String) throws -> PartialContent? {
                Thread.sleep(forTimeInterval: 0.05)
                return .source("x")
            }
        }
        let environment = Environment(partials: SlowSource())
        let error = thrownLiquidError {
            try environment.parse("{% render 'a' %}").render(options: RenderOptions(deadline: .now + .milliseconds(10)))
        }
        #expect(error?.kind == .limitExceeded(.deadline))
    }

    @Test func largePartialsAreChargedOncePerRender() {
        let partial = String(repeating: "x", count: 100 * 1_024)
        // Parsing costs a point per byte (102,401) and each write of the partial one per 32 bytes (3,200): three
        // renders cost about 112,050, and parsing the partial for each would cost about 316,850.
        let environment = Rendering.environment(
            limits: LiquidLimits(maxRenderScore: 150_000, maxRenderDuration: nil), partials: ["p": partial])
        let looped = "{% for i in (1..3) %}{% render 'p' %}{% endfor %}"
        #expect(throws: Never.self) { try Rendering.render(looped, in: environment) }
        let tight = Rendering.environment(
            limits: LiquidLimits(maxRenderScore: 100_000, maxRenderDuration: nil), partials: ["p": partial])
        #expect(Rendering.error("{% render 'p' %}", in: tight)?.kind == .limitExceeded(.renderScore))
    }

    @Test func loopsOverLargeObjectsSliceWithoutCopying() throws {
        let object = LiquidValue.object(LiquidObject((0..<100_000).map { ("k\($0)", .int($0)) }))
        let start = ContinuousClock.now
        for _ in 0..<200 {
            _ = try Rendering.render("{% for p in o limit: 1 offset: 99998 %}{{ p[0] }}{% endfor %}", ["o": object])
        }
        #expect(ContinuousClock.now - start < .seconds(2))
        #expect(
            try Rendering.render("{% for p in o limit: 1 offset: 99998 %}{{ p[0] }}{% endfor %}", ["o": object])
                == "k99998")
    }
}
