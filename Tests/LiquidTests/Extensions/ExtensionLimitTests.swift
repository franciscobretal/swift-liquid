import Liquid
import LiquidTestSupport
import Testing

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
        let limits = LiquidLimits(maxOutputBytes: 10)
        #expect(try error("{% repeat 11 %}x{% endrepeat %}", limits)?.kind == .limitExceeded(.outputBytes))
        #expect(try error("{% loud 'abcdefghijk' %}", limits)?.kind == .limitExceeded(.outputBytes))
        let environment = try ExtensionTesting.environment(limits: limits)
        #expect(try ExtensionTesting.render("{% repeat 10 %}x{% endrepeat %}", in: environment).count == 10)
    }

    @Test func renderScoreBoundsEveryOperation() throws {
        let limits = LiquidLimits(maxRenderScore: 1_000)
        #expect(try error("{% hostile write 1000 %}", limits)?.kind == .limitExceeded(.renderScore))
        #expect(try error("{% hostile evaluate 1000 %}", limits)?.kind == .limitExceeded(.renderScore))
        let emptyBodies = try error("{% repeat 1000 %}{% endrepeat %}", LiquidLimits(maxRenderScore: 1_000))
        #expect(emptyBodies?.kind == .limitExceeded(.renderScore))
        let environment = try ExtensionTesting.environment(limits: limits)
        #expect(try ExtensionTesting.render("{% hostile write 900 %}", in: environment) == "")
    }

    @Test func loopIterations() throws {
        let limits = LiquidLimits(maxLoopIterations: 10)
        let error = try error("{% for i in (1..5) %}{% endfor %}{% repeat 6 %}{% endrepeat %}", limits)
        #expect(error?.kind == .limitExceeded(.loopIterations))
        #expect(error?.location?.column == 34)
        #expect(try self.error("{% hostile iterate 11 %}", limits)?.kind == .limitExceeded(.loopIterations))
        let huge = try self.error("{% repeat 9223372036854775807 %}{% endrepeat %}", .default)
        #expect(huge?.kind == .limitExceeded(.loopIterations))
    }

    @Test func assignBytes() throws {
        let limits = LiquidLimits(maxAssignBytes: 10)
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
            limits: LiquidLimits(maxPartialDepth: 1_000), partials: ["self": partial])
        let error = thrownLiquidError { try ExtensionTesting.render("{% render 'self' %}", in: environment) }
        #expect(error?.kind == .limitExceeded(.partialDepth))
        #expect(error?.message.hasPrefix("Nesting too deep") == true)
    }
}
