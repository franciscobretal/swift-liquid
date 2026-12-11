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
        let limits = LiquidLimits(maxLoopIterations: 10, maxRenderDuration: nil)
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

    @Test func everyFilterArgumentScoresAPoint() throws {
        let any = Filter(name: "any_arguments") { input, _ in input }
        let arguments = (0..<100).map { "a\($0)" }.joined(separator: ", ")
        let source = "{{ x | any_arguments: \(arguments) }}"
        let generous = Rendering.environment(
            limits: LiquidLimits(maxRenderScore: 110, maxRenderDuration: nil), filters: [any])
        #expect(try Rendering.render(source, ["x": 1], in: generous) == "1")
        let tight = Rendering.environment(
            limits: LiquidLimits(maxRenderScore: 100, maxRenderDuration: nil), filters: [any])
        #expect(Rendering.error(source, ["x": 1], in: tight)?.kind == .limitExceeded(.renderScore))
    }

    @Test func renderScore() throws {
        let limits = LiquidLimits(maxRenderScore: 5, maxRenderDuration: nil)
        #expect(try Rendering.render("a{{ 1 }}b{{ 2 }}c", in: environment(limits)) == "a1b2c")
        let error = try #require(Rendering.error("a{{ 1 }}b{{ 2 }}c{{ 3 }}", in: environment(limits)))
        #expect(error.kind == .limitExceeded(.renderScore))
        #expect(error.message == "The render score exceeds the limit of 5")
        #expect(error.location?.column == 18)
        let loop = Rendering.error("{% for i in (1..5) %}{% endfor %}", in: environment(limits))
        #expect(loop?.kind == .limitExceeded(.renderScore))
    }

    @Test func outputBytes() throws {
        let limits = LiquidLimits(maxOutputBytes: 4, maxRenderDuration: nil)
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
        let limits = LiquidLimits(maxAssignBytes: 4, maxRenderDuration: nil)
        let long = Filter(name: "long") { input, _ in .string(input.outputText + input.outputText) }
        let many = Filter(name: "many") { input, _ in .array([input, input, input, input, input]) }
        let environment = Rendering.environment(limits: limits, filters: [long, many])
        #expect(try Rendering.render("{% assign a = 'abcd' %}{{ a }}", in: environment) == "abcd")
        let assign = try #require(Rendering.error("{% assign a = 'abcde' %}", in: environment))
        #expect(assign.kind == .limitExceeded(.assignBytes))
        #expect(assign.message == "Assignments in this render exceed the limit of 4 bytes")
        let capture = try #require(Rendering.error("{% capture c %}abc{{ 'de' }}{% endcapture %}", in: environment))
        #expect(capture.kind == .limitExceeded(.assignBytes))
        #expect(capture.message == "Assignments in this render exceed the limit of 4 bytes")
        #expect(capture.location?.column == 19)
        let filter = try #require(Rendering.error("x {{ 'abc' | long }}", in: environment))
        #expect(filter.kind == .limitExceeded(.assignBytes))
        #expect(filter.location?.column == 14)
        #expect(Rendering.error("{{ 1 | many }}", in: environment)?.kind == .limitExceeded(.assignBytes))
        #expect(
            Rendering.error("{% assign a = o %}", ["o": ["a": 1]], in: environment)?.kind
                == .limitExceeded(.assignBytes))
        #expect(LiquidValue.int(1).assignCost == 0)
        #expect(filter.message == "A value of 6 bytes exceeds the limit of 4")
    }

    @Test func assignBytesAddUpAcrossTheRender() throws {
        let environment = environment(LiquidLimits(maxAssignBytes: 10, maxRenderDuration: nil))
        #expect(
            try Rendering.render("{% assign a = 'abcde' %}{% assign b = 'fghij' %}{{ a }}{{ b }}", in: environment)
                == "abcdefghij")
        let assigns = try #require(
            Rendering.error("{% assign a = 'abcde' %}{% assign a = 'fghij' %}\n{% assign a = 'k' %}", in: environment))
        #expect(assigns.kind == .limitExceeded(.assignBytes))
        #expect(assigns.location?.line == 2)
        let captures = "{% for i in (1..3) %}{% capture c %}abcd{% endcapture %}{% endfor %}"
        #expect(Rendering.error(captures, in: environment)?.kind == .limitExceeded(.assignBytes))
        let mixed = "{% capture c %}abcdef{% endcapture %}{% assign a = 'ghijk' %}"
        #expect(Rendering.error(mixed, in: environment)?.kind == .limitExceeded(.assignBytes))
        let large = Rendering.environment(
            limits: LiquidLimits(maxAssignBytes: 3 * 1_024 * 1_024, maxRenderDuration: nil))
        let many = "{% for i in (1..100) %}{% capture c %}{{ big }}{% endcapture %}{% endfor %}"
        let error = Rendering.error(many, ["big": .string(String(repeating: "x", count: 1_024 * 1_024))], in: large)
        #expect(error?.kind == .limitExceeded(.assignBytes))
    }

    @Test func partialDepth() throws {
        let partials = ["a": "{% render 'b' %}", "b": "{% render 'c' %}", "c": "c"]
        #expect(
            try Rendering.render(
                "{% render 'a' %}",
                in: environment(LiquidLimits(maxPartialDepth: 3, maxRenderDuration: nil), partials: partials)) == "c")
        let error = try #require(
            Rendering.error(
                "{% render 'a' %}",
                in: environment(LiquidLimits(maxPartialDepth: 2, maxRenderDuration: nil), partials: partials)))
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

    /// The deadline is kept as a distance from a moment the process fixes, so one long before that moment has passed
    /// and one far beyond it never does.
    @Test func aDeadlineFarFromNowIsPassedOrNeverReached() throws {
        let source = "{% for i in (1..5000) %}{{ i }}{% endfor %}"
        let untimed = Rendering.environment(limits: LiquidLimits(maxRenderDuration: nil))
        let ancient = RenderOptions(deadline: .now - .seconds(Int64(1) << 40))
        #expect(Rendering.error(source, in: untimed, options: ancient)?.kind == .limitExceeded(.deadline))
        let distant = RenderOptions(deadline: .now + .seconds(Int64(1) << 40))
        #expect(throws: Never.self) { try Rendering.render(source, in: untimed, options: distant) }
    }

    @Test func perRenderLimitsOverrideTheEnvironment() throws {
        let source = "{% for i in (1..3) %}{% endfor %}"
        let options = RenderOptions(limits: LiquidLimits(maxLoopIterations: 2, maxRenderDuration: nil))
        #expect(Rendering.error(source, options: options)?.kind == .limitExceeded(.loopIterations))
        let generous = Rendering.environment(limits: LiquidLimits(maxLoopIterations: 1, maxRenderDuration: nil))
        #expect(try Rendering.render(source, in: generous, options: RenderOptions(limits: .default)) == "")
    }

    /// The deadline is checked every 64 loop iterations and while a filter reads many elements, so a render out of
    /// time stops within milliseconds, however much score it has left. A single filter call over 2,000 objects once
    /// ran 7 s past a 100 ms deadline.
    @Test(arguments: ["{{ i }}", "{{ list | map: 'a' | size }}", "{{ list | where: 'a' | size }}"])
    func aDeadlineHoldsWithinMilliseconds(body: String) throws {
        let list = LiquidValue.array(Array(repeating: ["a": 1], count: 10_000))
        // No output limit either: a release build writes `{{ i }}` fast enough to reach the default one first.
        let unlimited = LiquidLimits(
            maxLoopIterations: .max, maxRenderScore: .max, maxOutputBytes: .max,
            maxRenderDuration: .milliseconds(100))
        let template = try Rendering.environment(limits: unlimited).parse(
            "{% for i in (1..1000000000) %}\(body){% endfor %}")
        let clock = ContinuousClock()
        var error: LiquidError?
        let elapsed = clock.measure { error = thrownLiquidError { try template.render(["list": list]) } }
        #expect(error?.kind == .limitExceeded(.deadline))
        #expect(elapsed < .milliseconds(100) + .seconds(LimitTiming.budget / 20), "took \(elapsed)")
    }

    /// One call of an array filter on a host array of millions of elements ran up to 1.6 s past a 100 ms deadline,
    /// until the elements it reads and writes read the clock as they are charged.
    @Test(arguments: [
        "{{ big | join | size }}", "{{ big | sum }}", "{{ big | sort | size }}", "{{ big | uniq | size }}",
    ])
    func aDeadlineHoldsWithinOneArrayFilterCall(template: String) throws {
        let big = LiquidValue.array((0..<2_000_000).map { .int($0 % 1_000) })
        let unlimited = LiquidLimits(
            maxLoopIterations: .max, maxRenderScore: .max, maxOutputBytes: .max / 2, maxAssignBytes: .max / 2,
            maxRenderDuration: .milliseconds(20))
        let parsed = try Rendering.environment(limits: unlimited).parse(template)
        var error: LiquidError?
        let elapsed = ContinuousClock().measure { error = thrownLiquidError { try parsed.render(["big": big]) } }
        #expect(error?.kind == .limitExceeded(.deadline))
        // A debug build under load is too uneven to time one call this closely.
        if LimitTiming.checksDefaultLimitTime {
            #expect(elapsed < .milliseconds(20) + .seconds(LimitTiming.budget / 20), "took \(elapsed)")
        }
    }
}
