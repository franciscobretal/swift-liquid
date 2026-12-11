import Liquid
import LiquidTestSupport
import Testing

/// While a custom node renders, the render is moved to a host that the node's context reaches, and moved back when
/// the node returns. Nothing a template can see changes by it: scopes, counters, output and errors carry through
/// custom nodes nested in each other, next to each other and inside loops and partials, and the output is moved,
/// never copied.
@Suite("Custom node host")
struct CustomNodeHostTests {
    @Test func nestedCustomBlocksShareScopesOutputAndCounters() throws {
        let source = """
            {% assign seen = 'a' %}{% repeat 2 %}{{ index }}{% loud_block %}x{% repeat 2 %}{{ index }}\
            {% set seen = index %}{% loud seen %}{% increment n %}{% endrepeat %}y{% endloud_block %}{{ seen }}\
            {% endrepeat %}|{{ seen }}|{% increment n %}
            """
        #expect(try ExtensionTesting.render(source) == "1X110221Y22X112223Y2|2|4")
    }

    @Test func aRenderGoesOnAfterEachCustomNodeOfMany() throws {
        let source = String(repeating: "{% loud 'a' %}{{ 'b' }}{% set x = 1 %}", count: 200) + "{{ x }}"
        #expect(try ExtensionTesting.render(source) == String(repeating: "Ab", count: 200) + "1")
    }

    @Test func customNodesInsideLoopsAndPartialsReadTheScopeTheyAreIn() throws {
        let partials = ["row": "{% loud name %}{% repeat 2 %}{{ name }}{{ index }}{% endrepeat %}"]
        let environment = try ExtensionTesting.environment(partials: partials)
        let source = "{% for name in names %}{% render 'row', name: name %}{% loud forloop.index %} {% endfor %}"
        #expect(
            try ExtensionTesting.render(source, ["names": ["ab", "cd"]], in: environment) == "ABab1ab21 CDcd1cd22 ")
    }

    @Test func anErrorInsideNestedCustomBlocksIsLocatedAndLeavesTheTemplateUsable() throws {
        let environment = try ExtensionTesting.environment()
        let source =
            "{% repeat 1 %}{% loud_block %}a{% repeat 1 %}\n{% hostile throw %}{% endrepeat %}{% endloud_block %}{% endrepeat %}"
        let template = try environment.parse(source, name: "test")
        for _ in 0..<2 {
            do {
                _ = try template.render()
                Issue.record("expected the render to fail")
            } catch let error as LiquidError {
                #expect(error.kind == .render)
                #expect(error.message == "the host failed")
                #expect(error.location?.line == 2)
            }
        }
        let limited = try ExtensionTesting.environment(limits: LiquidLimits(maxOutputBytes: 3, maxRenderDuration: nil))
        let long = "{% repeat 2 %}{% loud_block %}ab{% endloud_block %}{% endrepeat %}"
        #expect(Rendering.error(long, in: limited)?.kind == .limitExceeded(.outputBytes))
    }

    @Test func aBreakInsideNestedCustomBlocksEndsTheBlockThatLoops() throws {
        let source =
            "{% for i in (1..3) %}{{ i }}{% repeat 2 %}{% repeat 2 %}{% if i == 2 %}{% break %}{% endif %}.{% endrepeat %}{% endrepeat %}{% endfor %}"
        #expect(try ExtensionTesting.render(source) == "1....23....")
    }

    /// Were the output copied when the render moves to a host, each custom tag would copy all that is written so
    /// far, and a page of them would take time that grows with the square of its length.
    @Test func manyCustomTagsOnALongPageRenderInLinearTime() throws {
        let environment = try ExtensionTesting.environment()
        let growth = Scaling.leastGrowth(below: 24) {
            Scaling.growth(base: 500) { count in
                let source = String(repeating: "{% loud 'a' %}" + String(repeating: "x", count: 100), count: count)
                let template = try? environment.parse(source, name: "test")
                #expect(template != nil)
                return { _ = try? template?.render() }
            }
        }
        #expect(growth < 24, "eight times the tags took \(growth) times as long")
    }
}
