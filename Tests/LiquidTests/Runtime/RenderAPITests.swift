import Liquid
import LiquidTestSupport
import Testing

private struct BadgeTag: LiquidTag {
    static let name = "badge"

    struct Node: LiquidNode {
        func render(into context: inout RenderContext) throws {
            try context.write(.safe("<i>badge</i>"))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        Node()
    }
}

@Suite("Render API")
struct RenderAPITests {
    @Test func renderingWithoutGlobals() throws {
        let template = try Environment().parse("Hello")
        #expect(try template.render() == "Hello")
        #expect(try template.render(options: RenderOptions()) == "Hello")
    }

    @Test func buffersCollectSeveralRenders() throws {
        let template = try Environment().parse("{{ n }};")
        var buffer = OutputBuffer(reservingCapacity: 64)
        try template.render(["n": 1], into: &buffer)
        try template.render(["n": 22], into: &buffer, options: RenderOptions())
        #expect(buffer.text == "1;22;")
        #expect(buffer.byteCount == 5)
        buffer.removeAll()
        #expect(buffer.text.isEmpty)
        #expect(buffer.byteCount == 0)
        #expect(OutputBuffer(reservingCapacity: -1).byteCount == 0)
    }

    @Test func eachRenderCountsOnlyItsOwnBytes() throws {
        let environment = Environment(limits: LiquidLimits(maxOutputBytes: 3, maxRenderDuration: nil))
        let template = try environment.parse("abc")
        var buffer = OutputBuffer()
        try template.render(into: &buffer)
        try template.render(into: &buffer)
        #expect(buffer.text == "abcabc")
        let unbounded = Environment(limits: LiquidLimits(maxOutputBytes: .max, maxRenderDuration: nil))
        try unbounded.parse("x").render(into: &buffer)
        #expect(buffer.byteCount == 7)
    }

    @Test func aFailedRenderKeepsWhatItWroteAndLeavesTheBufferUsable() throws {
        let environment = Environment(
            limits: LiquidLimits(maxOutputBytes: 4, maxAssignBytes: 2, maxRenderDuration: nil))
        var buffer = OutputBuffer()
        let error = thrownLiquidError { try environment.parse("ab{{ 'cde' }}").render(into: &buffer) }
        #expect(error?.kind == .limitExceeded(.outputBytes))
        #expect(buffer.text == "ab")
        let inCapture = thrownLiquidError {
            try environment.parse("z{% capture c %}xyz{% endcapture %}").render(into: &buffer)
        }
        #expect(inCapture?.kind == .limitExceeded(.assignBytes))
        #expect(buffer.text == "abz")
        try environment.parse("!").render(into: &buffer)
        #expect(buffer.text == "abz!")
    }

    @Test func utcOffsetsBeyondEighteenHoursAreRejected() throws {
        let template = try Environment().parse("x")
        #expect(try template.render(options: RenderOptions(utcOffset: -RenderOptions.maxUTCOffset)) == "x")
        let error = thrownLiquidError { try template.render(options: RenderOptions(utcOffset: 18 * 3_600 + 1)) }
        #expect(error?.kind == .argument)
        #expect(error?.location == nil)
    }

    @Test func nowDefaultsToTheWallClockReadOnce() throws {
        let now = Filter(name: "now") { _, _, context in .double(context.now) }
        let environment = Environment(filters: [now])
        let output = try environment.parse("{{ 1 | now }} {{ 1 | now }}").render()
        let parts = output.split(separator: " ")
        #expect(parts.count == 2)
        #expect(parts.first == parts.last)
        #expect((Double(parts.first.map(String.init) ?? "") ?? 0) > 1_700_000_000)
        #expect(try environment.parse("{{ 1 | now }}").render(options: RenderOptions(now: 12.5)) == "12.5")
    }

    @Test func filtersSeeTheEffectiveLimits() throws {
        let limit = Filter(name: "limit") { _, _, context in .int(context.limits.maxAssignBytes) }
        let template = try Environment(filters: [limit]).parse("{{ 1 | limit }}")
        #expect(try template.render() == String(LiquidLimits.default.maxAssignBytes))
        #expect(
            try template.render(options: RenderOptions(limits: LiquidLimits(maxAssignBytes: 9, maxRenderDuration: nil)))
                == "9")
    }

    @Test func foreignFilterErrorsBecomeLocatedRenderErrors() throws {
        struct Oops: Error {}
        let failing = Filter(name: "failing") { _, _ in throw Oops() }
        let located = Filter(name: "located") { _, _ in
            throw LiquidError(
                kind: .argument, message: "kept",
                location: TemplateLocation(templateName: "own", line: 9, column: 9, offset: 0))
        }
        let environment = Environment(filters: [failing, located])
        let error = thrownLiquidError { try environment.parse("\n {{ 1 | failing }}", name: "page").render() }
        #expect(error?.kind == .render)
        #expect(error?.location?.templateName == "page")
        #expect(error?.location?.line == 2)
        let kept = thrownLiquidError { try environment.parse("{{ 1 | located }}").render() }
        #expect(kept?.location?.templateName == "own")
    }

    @Test func undefinedFiltersInLaxModeReturnTheirInput() throws {
        #expect(try Environment(syntax: .lax).parse("{{ 'a' | nope: 1 }}").render() == "a")
    }

    @Test func customTagsRender() throws {
        let environment = try Environment(tags: [BadgeTag.self])
        #expect(try environment.parse("a{% badge %}b").render() == "a<i>badge</i>b")
    }

    @Test func templatesRenderConcurrently() async throws {
        let template = try Environment().parse("{% for i in (1..50) %}{{ i }}-{{ n }};{% endfor %}")
        let outputs = try await withThrowingTaskGroup(of: (Int, String).self) { group in
            for n in 0..<32 {
                group.addTask { (n, try template.render(["n": .int(n)])) }
            }
            return try await group.reduce(into: [Int: String]()) { $0[$1.0] = $1.1 }
        }
        #expect(outputs.count == 32)
        for (n, output) in outputs {
            #expect(try output == template.render(["n": .int(n)]))
        }
    }

    /// Nothing a render changes outlives it: counters, `cycle` positions, `ifchanged`, assignments and the limits'
    /// counts all start afresh, so one render can neither observe nor exhaust another.
    @Test func nothingLeaksFromOneRenderToTheNext() throws {
        let partials = ["p": "{% increment n %}"]
        let source = """
            {% cycle 'a', 'b' %}{% increment n %}{% decrement d %}{% ifchanged %}x{% endifchanged %}\
            {{ seen }}{% assign seen = 'yes' %}{% render 'p' %}{% for i in (1..6) %}{% endfor %}
            """
        let environment = Rendering.environment(
            limits: LiquidLimits(maxLoopIterations: 6, maxRenderDuration: nil), partials: partials)
        let template = try environment.parse(source)
        let first = try template.render([:], options: RenderOptions(now: 0))
        #expect(first == "a0-1x0")
        #expect(try template.render([:], options: RenderOptions(now: 0)) == first)
    }
}
