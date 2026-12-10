import Liquid
import LiquidTestSupport
import Testing

/// `{% list a, b c … %}`: reads expressions to the end of the markup, with optional commas between them.
private struct ListTag: LiquidTag {
    static let name = "list"

    struct Node: LiquidNode {
        func render(into context: inout RenderContext) throws {}
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        while !parser.isAtEnd {
            _ = try parser.parseExpression()
            _ = parser.consume(",")
        }
        return Node()
    }
}

/// `{% located %}…{% endlocated %}`: reads where its tag is, once its end tag is reached, as a host reporting a
/// location does.
private struct LocatedBlock: LiquidBlock {
    static let name = "located"

    struct Node: LiquidNode {
        func render(into context: inout RenderContext) throws {}
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        _ = parser.location
        return Node()
    }
}

/// `{% placed %}`: reads where it is, as a host reporting a location does.
private struct PlacedTag: LiquidTag {
    static let name = "placed"

    struct Node: LiquidNode {
        func render(into context: inout RenderContext) throws {}
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        _ = parser.location
        return Node()
    }
}

/// Hostile templates that once took time quadratic in their size. Each must grow about linearly: eight times the
/// input may take at most `maxGrowth` times as long, half the sixty-four times quadratic work would take. The base
/// is large enough that each parse takes milliseconds, so timer noise and parallel tests cannot decide the result.
@Suite("Linear time")
struct LinearTimeTests {
    private static let maxGrowth = 32.0
    private static let base = 64 * 1024
    private static let attempts = 3
    private let environment = TestEnvironments.environment(
        .strict, limits: LiquidLimits(maxSourceBytes: 16 << 20, maxRenderDuration: nil))

    /// `prefix`, then `unit` repeated to about `bytes` bytes, then `suffix`.
    private static func repeated(_ prefix: String, _ unit: String, _ suffix: String, bytes: Int) -> String {
        prefix + String(repeating: unit, count: bytes / unit.utf8.count) + suffix
    }

    private func expectLinear(
        _ prefix: String, _ unit: String, _ suffix: String = "", in environment: Environment? = nil
    ) {
        let growth = Scaling.leastGrowth(attempts: Self.attempts, below: Self.maxGrowth) {
            Scaling.parseGrowth(base: Self.base, in: environment ?? self.environment) {
                Self.repeated(prefix, unit, suffix, bytes: $0)
            }
        }
        #expect(growth < Self.maxGrowth, "\(prefix)\(unit)… grew \(growth)×")
    }

    @Test(arguments: [
        ("{% raw %}", "{%endraw"), ("{% doc %}", "{%enddoc"), ("{% comment %}{% raw %}", "{%endraw"),
        ("{% comment %}", "{{ {%"), ("{% raw %}", "{{ x"), ("{% raw %}", "{{x%}"), ("{% doc %}", "{{x%}"),
        ("{% comment %}{% raw %}", "{{x%}"),
    ])
    func unclosedVerbatimBodies(prefix: String, unit: String) {
        expectLinear(prefix, unit)
        #expect(TestEnvironments.parseError(Self.repeated(prefix, unit, "", bytes: 64))?.kind == .syntax)
    }

    /// Output tokens cut at a `}` after a `%` may close a verbatim body, so the lexer reads each for a tag name.
    @Test(arguments: [
        ("{% raw %}", "{% endraw %}"), ("{% doc %}", "{% enddoc %}"),
        ("{% comment %}{% raw %}", "{% endraw %}{% endcomment %}"),
    ])
    func closedVerbatimBodiesOfCutOutputs(prefix: String, suffix: String) {
        expectLinear(prefix, "{{x%}", suffix)
        #expect(TestEnvironments.parseError(Self.repeated(prefix, "{{x%}", suffix, bytes: 64)) == nil)
    }

    @Test(arguments: [SyntaxMode.strict, .warn, .lax])
    func longFilterChains(mode: SyntaxMode) {
        let environment = TestEnvironments.environment(
            mode, limits: LiquidLimits(maxSourceBytes: 16 << 20, maxRenderDuration: nil))
        expectLinear("{{ x", " | upcase", " }}", in: environment)
        guard mode != .strict else {
            return
        }
        expectLinear("{{ x !", " | upcase", " }}", in: environment)
        expectLinear("{{ x !", " | nope: 1", " }}", in: environment)
    }

    @Test(arguments: [SyntaxMode.strict, .lax])
    func manyTablerowAttributes(mode: SyntaxMode) {
        let environment = TestEnvironments.environment(
            mode, limits: LiquidLimits(maxSourceBytes: 16 << 20, maxRenderDuration: nil))
        expectLinear("{% tablerow i in a", " cols: 1", " %}{% endtablerow %}", in: environment)
    }

    @Test func manyWarningsOnOneLine() {
        let environment = TestEnvironments.environment(
            .warn, limits: LiquidLimits(maxSourceBytes: 16 << 20, maxRenderDuration: nil))
        expectLinear("", "{{ a b }}", in: environment)
    }

    /// Markup the tags' lax regexes read: unanchored searches that must skip what they reject only once.
    @Test(arguments: [
        ("{% assign ", "a b.c (d) ", "= 1 %}"),
        ("{% assign ", "a ! ", "%}"),
        ("{% capture ", "! ", "%}{% endcapture %}"),
        ("{% cycle 'a' ", "b, c: ", "%}"),
        ("{% tablerow ", "a b ", "in c %}{% endtablerow %}"),
        ("{% tablerow i in c ", "x: ", "%}{% endtablerow %}"),
        ("{% render ", "! ", "'a' %}"),
        ("{% render 'a' ", "x y: ", "%}"),
        ("{% include ", "! ", "a %}"),
        ("{% case x %}{% when ", "b, c 1 ", "%}{% endcase %}"),
    ])
    func laxTagMarkup(prefix: String, unit: String, suffix: String) {
        let environment = TestEnvironments.environment(
            .lax, limits: LiquidLimits(maxSourceBytes: 16 << 20, maxRenderDuration: nil))
        expectLinear(prefix, unit, suffix, in: environment)
    }

    @Test(arguments: [SyntaxMode.strict, .warn, .lax])
    func customTagsReadingManyExpressions(mode: SyntaxMode) throws {
        let environment = try Environment(
            limits: LiquidLimits(maxSourceBytes: 16 << 20, maxRenderDuration: nil), syntax: mode,
            tags: [ListTag.self, LocatedBlock.self, PlacedTag.self])
        expectLinear("{% list ", "a . ", "a [ %}", in: environment)
        expectLinear("{% list ", "a, ", "a %}", in: environment)
        expectLinear("{% list ", "a b ", "a %}", in: environment)
    }

    @Test func locationsResolvedBackwardsOnOneLongLine() throws {
        let environment = try Environment(
            limits: LiquidLimits(maxSourceBytes: 16 << 20, maxRenderDuration: nil),
            tags: [LocatedBlock.self, PlacedTag.self])
        expectLinear("", "{% located %}{% placed %}{% endlocated %}", in: environment)
    }
}
