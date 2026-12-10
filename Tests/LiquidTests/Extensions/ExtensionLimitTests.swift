import Liquid
import LiquidTestSupport
import Testing

/// `{% spin count %}…{% endspin %}` or `{% spin count capture %}`: renders or captures its body `count` times,
/// ignoring `break` and `continue`, as a careless host loop would.
private struct SpinBlock: LiquidBlock {
    static let name = "spin"

    struct Node: LiquidNode {
        let count: LiquidExpression
        let captures: Bool
        let body: LiquidBody

        func render(into context: inout RenderContext) throws {
            guard case .int(let count) = try context.evaluate(count) else {
                return
            }
            for _ in 0..<count {
                if captures {
                    _ = try context.capture(body)
                } else {
                    try context.render(body)
                }
            }
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        let count = try parser.parseExpression()
        let captures = parser.consume("capture")
        try parser.expectEnd()
        return Node(count: count, captures: captures, body: parser.body)
    }
}

/// Every limit a custom tag or block can reach, breached through the render context.
@Suite("Extension limits")
struct ExtensionLimitTests {
    private func error(_ source: String, _ limits: LiquidLimits, options: RenderOptions = RenderOptions()) throws
        -> LiquidError?
    {
        let environment = try ExtensionTesting.environment(limits: limits)
        return thrownLiquidError { try ExtensionTesting.render(source, in: environment, options: options) }
    }

    @Test func outputBytes() throws {
        let limits = LiquidLimits(maxOutputBytes: 10, maxRenderDuration: nil)
        #expect(try error("{% repeat 11 %}x{% endrepeat %}", limits)?.kind == .limitExceeded(.outputBytes))
        #expect(try error("{% loud 'abcdefghijk' %}", limits)?.kind == .limitExceeded(.outputBytes))
        let environment = try ExtensionTesting.environment(limits: limits)
        #expect(try ExtensionTesting.render("{% repeat 10 %}x{% endrepeat %}", in: environment).count == 10)
    }

    @Test func renderScoreBoundsEveryOperation() throws {
        let limits = LiquidLimits(maxRenderScore: 1_000, maxRenderDuration: nil)
        #expect(try error("{% hostile write 1000 %}", limits)?.kind == .limitExceeded(.renderScore))
        #expect(try error("{% hostile evaluate 1000 %}", limits)?.kind == .limitExceeded(.renderScore))
        let emptyBodies = try error(
            "{% repeat 1000 %}{% endrepeat %}", LiquidLimits(maxRenderScore: 1_000, maxRenderDuration: nil))
        #expect(emptyBodies?.kind == .limitExceeded(.renderScore))
        let environment = try ExtensionTesting.environment(limits: limits)
        #expect(try ExtensionTesting.render("{% hostile write 900 %}", in: environment) == "")
    }

    @Test(arguments: ["", " capture"])
    func bodiesSkippedAfterAnInterruptStillCountTowardsTheScore(mode: String) throws {
        let environment = try Environment(
            limits: LiquidLimits(maxRenderScore: 1_000, maxRenderDuration: nil), tags: [SpinBlock.self])
        let source = "{% for i in (1..1) %}{% spin 1000000000\(mode) %}{% break %}{% endspin %}{% endfor %}"
        let error = thrownLiquidError { try environment.parse(source).render() }
        #expect(error?.kind == .limitExceeded(.renderScore))
        let within = "{% for i in (1..1) %}{% spin 900\(mode) %}{% break %}{% endspin %}{% endfor %}"
        #expect(try environment.parse(within).render() == "")
    }

    @Test(arguments: ["", " capture"])
    func bodiesSkippedAfterAnInterruptStillCheckTheDeadline(mode: String) throws {
        let environment = try Environment(tags: [SpinBlock.self])
        let source = "{% for i in (1..1) %}{% spin 1000000000\(mode) %}{% continue %}{% endspin %}{% endfor %}"
        let past = RenderOptions(deadline: .now - .seconds(1))
        let error = thrownLiquidError { try environment.parse(source).render(options: past) }
        #expect(error?.kind == .limitExceeded(.deadline))
    }

    @Test func loopIterations() throws {
        let limits = LiquidLimits(maxLoopIterations: 10, maxRenderDuration: nil)
        let error = try error("{% for i in (1..5) %}{% endfor %}{% repeat 6 %}{% endrepeat %}", limits)
        #expect(error?.kind == .limitExceeded(.loopIterations))
        #expect(error?.location?.column == 34)
        #expect(try self.error("{% hostile iterate 11 %}", limits)?.kind == .limitExceeded(.loopIterations))
        // The largest count still stops at the loop limit, without a million iterations first.
        let huge = try self.error(
            "{% repeat 9223372036854775807 %}{% endrepeat %}",
            LiquidLimits(maxLoopIterations: 1_000, maxRenderDuration: nil))
        #expect(huge?.kind == .limitExceeded(.loopIterations))
    }

    @Test func assignBytes() throws {
        let limits = LiquidLimits(maxAssignBytes: 10, maxRenderDuration: nil)
        #expect(try error("{% hostile assign 11 %}", limits)?.kind == .limitExceeded(.assignBytes))
        #expect(try error("{% set a = 'abcdef' %}{% set b = 'ghijk' %}", limits)?.kind == .limitExceeded(.assignBytes))
        let captured = try error("{% loud_block %}{% repeat 11 %}x{% endrepeat %}{% endloud_block %}", limits)
        #expect(captured?.kind == .limitExceeded(.assignBytes))
        let environment = try ExtensionTesting.environment(limits: limits)
        #expect(try ExtensionTesting.render("{% hostile assign 10 %}{{ big.size }}", in: environment) == "10")
    }

    @Test func deadline() throws {
        let past = RenderOptions(deadline: .now - .seconds(1))
        let error = try error("{% hostile write 5000 %}", .default, options: past)
        #expect(error?.kind == .limitExceeded(.deadline))
        let bodies = try self.error("{% repeat 5000 %}{% endrepeat %}", .default, options: past)
        #expect(bodies?.kind == .limitExceeded(.deadline))
    }

    @Test func nestingThroughPartials() throws {
        let partial =
            String(repeating: "{% repeat 1 %}", count: 50) + "{% render 'self' %}"
            + String(repeating: "{% endrepeat %}", count: 50)
        let environment = try ExtensionTesting.environment(
            limits: LiquidLimits(maxPartialDepth: 1_000, maxRenderDuration: nil), partials: ["self": partial])
        let error = thrownLiquidError { try ExtensionTesting.render("{% render 'self' %}", in: environment) }
        #expect(error?.kind == .limitExceeded(.partialDepth))
        #expect(error?.message.hasPrefix("Nesting too deep") == true)
    }
}
