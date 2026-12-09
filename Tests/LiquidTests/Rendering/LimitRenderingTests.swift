import Liquid
import LiquidTestSupport
import Testing

/// Every render limit, breached: each throws its own kind, located where the render reached it.
@Suite("Render limits")
struct LimitRenderingTests {
    private func environment(_ limits: LiquidLimits, partials: [String: String] = [:]) -> Environment {
        Rendering.environment(limits: limits, partials: partials)
    }

    @Test func loopIterations() throws {
        let limits = LiquidLimits(maxLoopIterations: 10)
        #expect(try Rendering.render("{% for i in (1..10) %}{% endfor %}", in: environment(limits)) == "")
        let error = try #require(
            Rendering.error(
                "{% for i in (1..5) %}{% endfor %}\n{% for i in (1..6) %}{% endfor %}", in: environment(limits)))
        #expect(error.kind == .limitExceeded(.loopIterations))
        #expect(error.message == "Loops ran more than the limit of 10 iterations")
        #expect(error.location?.line == 2)
        let huge = Rendering.error("{% for i in (1..9223372036854775807) %}{% endfor %}")
        #expect(huge?.kind == .limitExceeded(.loopIterations))
        let tablerow = Rendering.error("{% tablerow i in (1..11) %}{% endtablerow %}", in: environment(limits))
        #expect(tablerow?.kind == .limitExceeded(.loopIterations))
    }

    @Test func renderScore() throws {
        let limits = LiquidLimits(maxRenderScore: 5)
        #expect(try Rendering.render("a{{ 1 }}b{{ 2 }}c", in: environment(limits)) == "a1b2c")
        let error = try #require(Rendering.error("a{{ 1 }}b{{ 2 }}c{{ 3 }}", in: environment(limits)))
        #expect(error.kind == .limitExceeded(.renderScore))
        #expect(error.message == "The render score exceeds the limit of 5")
        #expect(error.location?.column == 18)
        let loop = Rendering.error("{% for i in (1..5) %}{% endfor %}", in: environment(limits))
        #expect(loop?.kind == .limitExceeded(.renderScore))
    }

    @Test func outputBytes() throws {
        let limits = LiquidLimits(maxOutputBytes: 4)
        #expect(try Rendering.render("ab{{ 'cd' }}", in: environment(limits)) == "abcd")
        let error = try #require(Rendering.error("ab{{ 'cde' }}", in: environment(limits)))
        #expect(error.kind == .limitExceeded(.outputBytes))
        #expect(error.message == "The output exceeds the limit of 4 bytes")
        #expect(error.location?.column == 3)
        #expect(
            Rendering.error("{{ list }}", ["list": ["ab", "cd", "e"]], in: environment(limits))?.kind
                == .limitExceeded(.outputBytes))
        #expect(
            Rendering.error("{% ifchanged %}abcde{% endifchanged %}", in: environment(limits))?.kind
                == .limitExceeded(.outputBytes))
        #expect(Rendering.error("€€", in: environment(limits))?.kind == .limitExceeded(.outputBytes))
    }

    @Test func assignBytes() throws {
        let limits = LiquidLimits(maxAssignBytes: 4)
        let long = Filter(name: "long") { input, _ in .string(input.outputText + input.outputText) }
        let many = Filter(name: "many") { input, _ in .array([input, input, input, input, input]) }
        let environment = Rendering.environment(limits: limits, filters: [long, many])
        #expect(try Rendering.render("{% assign a = 'abcd' %}{{ a }}", in: environment) == "abcd")
        let assign = try #require(Rendering.error("{% assign a = 'abcde' %}", in: environment))
        #expect(assign.kind == .limitExceeded(.assignBytes))
        #expect(assign.message == "A value of 5 bytes exceeds the limit of 4")
        let capture = try #require(Rendering.error("{% capture c %}abc{{ 'de' }}{% endcapture %}", in: environment))
        #expect(capture.kind == .limitExceeded(.assignBytes))
        #expect(capture.message == "A captured value exceeds the limit of 4 bytes")
        let filter = try #require(Rendering.error("x {{ 'abc' | long }}", in: environment))
        #expect(filter.kind == .limitExceeded(.assignBytes))
        #expect(filter.location?.column == 14)
        #expect(Rendering.error("{{ 1 | many }}", in: environment)?.kind == .limitExceeded(.assignBytes))
        #expect(
            Rendering.error("{% assign a = o %}", ["o": ["a": 1]], in: environment)?.kind
                == .limitExceeded(.assignBytes))
        #expect(LiquidValue.int(1).assignCost == 0)
    }

    @Test func partialDepth() throws {
        let partials = ["a": "{% render 'b' %}", "b": "{% render 'c' %}", "c": "c"]
        #expect(
            try Rendering.render(
                "{% render 'a' %}", in: environment(LiquidLimits(maxPartialDepth: 3), partials: partials)) == "c")
        let error = try #require(
            Rendering.error("{% render 'a' %}", in: environment(LiquidLimits(maxPartialDepth: 2), partials: partials)))
        #expect(error.kind == .limitExceeded(.partialDepth))
        #expect(error.message == "Partials nest more than the limit of 2 levels")
        #expect(error.location?.templateName == "b")
    }

    @Test func deadline() throws {
        let past = ContinuousClock.now - .seconds(1)
        let source = "{% for i in (1..5000) %}{{ i }}{% endfor %}"
        let error = try #require(Rendering.error(source, options: RenderOptions(deadline: past)))
        #expect(error.kind == .limitExceeded(.deadline))
        #expect(error.message == "The render ran past its deadline")
        let byLimit = Rendering.environment(limits: LiquidLimits(maxRenderDuration: .zero))
        #expect(Rendering.error(source, in: byLimit)?.kind == .limitExceeded(.deadline))
        let generous = Rendering.environment(limits: LiquidLimits(maxRenderDuration: .seconds(Int64.max)))
        #expect(throws: Never.self) { try Rendering.render(source, in: generous) }
        let both = RenderOptions(deadline: .now + .seconds(60))
        #expect(throws: Never.self) { try Rendering.render(source, in: generous, options: both) }
        #expect(try Rendering.render("{{ 1 }}", options: RenderOptions(deadline: past)) == "1")
    }

    @Test func perRenderLimitsOverrideTheEnvironment() throws {
        let source = "{% for i in (1..3) %}{% endfor %}"
        let options = RenderOptions(limits: LiquidLimits(maxLoopIterations: 2))
        #expect(Rendering.error(source, options: options)?.kind == .limitExceeded(.loopIterations))
        let generous = Rendering.environment(limits: LiquidLimits(maxLoopIterations: 1))
        #expect(try Rendering.render(source, in: generous, options: RenderOptions(limits: .default)) == "")
    }

    @Test func nestingAcrossPartialsIsBounded() throws {
        let deep =
            String(repeating: "{% if true %}", count: 100) + "{% render 'next' %}"
            + String(repeating: "{% endif %}", count: 100)
        let environment = Rendering.environment(
            limits: LiquidLimits(maxParseDepth: 128, maxPartialDepth: 1_000),
            partials: ["next": deep.replacingOccurrences(of: "'next'", with: "'last'"), "last": "x"])
        let error = try #require(Rendering.error(deep, in: environment))
        #expect(error.kind == .limitExceeded(.partialDepth))
        #expect(error.message.hasPrefix("Nesting too deep"))
    }
}
