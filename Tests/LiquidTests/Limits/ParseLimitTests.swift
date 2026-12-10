import Foundation
import Liquid
import LiquidTestSupport
import Testing

@Suite("Parse limits")
struct ParseLimitTests {
    private func nested(_ open: String, _ close: String, depth: Int) -> String {
        String(repeating: open, count: depth) + String(repeating: close, count: depth)
    }

    @Test func sourceLargerThanTheLimitIsRejectedBeforeLexing() {
        let limits = LiquidLimits(maxSourceBytes: 10, maxRenderDuration: nil)
        let tooLarge = TestEnvironments.parseError("{{ unterminated output", limits: limits)
        #expect(tooLarge?.kind == .limitExceeded(.sourceBytes))
        #expect(tooLarge?.location == nil)
        #expect(
            TestEnvironments.parseError(String(repeating: "é", count: 6), limits: limits)?.kind
                == .limitExceeded(.sourceBytes))
    }

    @Test func sourceOfExactlyTheLimitParses() throws {
        let source = String(repeating: "a", count: 64)
        #expect(throws: Never.self) {
            try TestEnvironments.environment(limits: LiquidLimits(maxSourceBytes: 64, maxRenderDuration: nil)).parse(
                source)
        }
    }

    @Test func blockNestingAtTheLimitParsesAndOneDeeperFails() throws {
        let limits = LiquidLimits(maxParseDepth: 3, maxRenderDuration: nil)
        #expect(throws: Never.self) {
            try TestEnvironments.environment(limits: limits).parse(nested("{% if a %}", "{% endif %}", depth: 3))
        }
        let error = TestEnvironments.parseError(nested("{% if a %}", "{% endif %}", depth: 4), limits: limits)
        #expect(error?.kind == .limitExceeded(.parseDepth))
        #expect(error?.location?.column == 31)
    }

    @Test(arguments: [
        ("{% if a %}", "{% endif %}"), ("{% unless a %}", "{% endunless %}"), ("{% for a in b %}", "{% endfor %}"),
        ("{% case a %}{% when 1 %}", "{% endcase %}"), ("{% capture a %}", "{% endcapture %}"),
        ("{% tablerow a in b %}", "{% endtablerow %}"), ("{% ifchanged %}", "{% endifchanged %}"),
    ])
    func tenThousandNestedBlocksThrowInsteadOfCrashing(open: String, close: String) {
        let error = TestEnvironments.parseError(nested(open, close, depth: 10_000))
        #expect(error?.kind == .limitExceeded(.parseDepth))
    }

    @Test func unclosedDeepNestingAlsoHitsTheLimit() {
        let error = TestEnvironments.parseError(String(repeating: "{% if a %}", count: 10_000))
        #expect(error?.kind == .limitExceeded(.parseDepth))
    }

    @Test func nestedLiquidTagsCountAsBlocks() {
        let source = "{% liquid " + String(repeating: "liquid ", count: 5_000) + "echo 1 %}"
        #expect(TestEnvironments.parseError(source)?.kind == .limitExceeded(.parseDepth))
    }

    @Test func liquidTagBlocksCountToo() {
        let lines = String(repeating: "if a\n", count: 500) + String(repeating: "endif\n", count: 500)
        #expect(TestEnvironments.parseError("{% liquid\n\(lines)%}")?.kind == .limitExceeded(.parseDepth))
    }

    @Test(arguments: [SyntaxMode.strict, .warn, .lax])
    func deepBracketPathsThrowInsteadOfCrashing(mode: SyntaxMode) {
        let unbalanced = "{{ a" + String(repeating: "[", count: 100_000) + " }}"
        #expect(TestEnvironments.parseError(unbalanced, mode)?.kind == .limitExceeded(.parseDepth))
        let balanced = "{{ " + nested("[", "]", depth: 100_000) + " }}"
        #expect(TestEnvironments.parseError(balanced, mode)?.kind == .limitExceeded(.parseDepth))
    }

    @Test func deepRangesAndFilterArgumentsThrow() {
        #expect(
            TestEnvironments.parseError("{{ " + String(repeating: "(", count: 50_000) + " }}")?.kind
                == .limitExceeded(.parseDepth))
        let argument = "{{ x | default: " + String(repeating: "a[", count: 1_000) + " }}"
        #expect(TestEnvironments.parseError(argument)?.kind == .limitExceeded(.parseDepth))
    }

    @Test func laxRecoveryIsBoundedToo() {
        let source = "{{ =" + nested("[", "]", depth: 500) + " }}"
        #expect(TestEnvironments.parseError(source, .lax)?.kind == .limitExceeded(.parseDepth))
        #expect(TestEnvironments.parseError("{{ ," + nestedRange(depth: 50) + " }}", .lax) == nil)
        let deepRange = "{{ ," + nestedRange(depth: 200) + " }}"
        #expect(TestEnvironments.parseError(deepRange, .lax)?.kind == .limitExceeded(.parseDepth))
    }

    @Test func expressionNestingAtTheLimitParses() throws {
        let limits = LiquidLimits(maxParseDepth: 4, maxRenderDuration: nil)
        #expect(throws: Never.self) { try TestEnvironments.environment(limits: limits).parse("{{ a[b[c[d]]] }}") }
        #expect(TestEnvironments.parseError("{{ a[b[c[d[e]]]] }}", limits: limits)?.kind == .limitExceeded(.parseDepth))
    }

    /// `case`, `when`, `cycle`, `tablerow`, `include` and `render` are read the lax way in every mode, as Shopify
    /// reads them; warn mode also tries the strict grammar, only for its warnings. A value nested past the depth
    /// limit once failed in warn mode alone, because the strict attempt's limit error escaped.
    @Test(arguments: [
        "{% case V %}{% endcase %}", "{% case a %}{% when V %}{% endcase %}", "{% cycle V, 1 %}",
        "{% tablerow i in V %}{% endtablerow %}", "{% include 'p', k: V %}", "{% render 'p' with V %}",
        "{% render 'p', k: V %}", "{% include 'p' for V %}",
    ])
    func everyModeAgreesOnValuesNestedPastTheLimit(markup: String) {
        for depth in [99, 100, 101, 5_000] {
            let shapes = [
                "a" + String(repeating: "[", count: depth), (0..<depth).reduce("a") { inner, _ in "a[\(inner)]" },
                nested("[", "]", depth: depth),
            ]
            for value in shapes {
                let source = markup.replacingOccurrences(of: "V", with: value)
                let outcomes = [SyntaxMode.strict, .warn, .lax].map { TestEnvironments.parseError(source, $0)?.kind }
                #expect(outcomes[1] == outcomes[2], "warn and lax differ at depth \(depth) in \(markup)")
                #expect(outcomes[0] == outcomes[2], "strict and lax differ at depth \(depth) in \(markup)")
            }
        }
    }

    @Test func warnModeKeepsTheLaxReadingWhenTheStrictAttemptNestsTooDeep() throws {
        let source = "{% cycle a" + String(repeating: "[", count: 150) + ", 1 %}"
        let template = try TestEnvironments.environment(.warn).parse(source)
        let lax = try TestEnvironments.environment(.lax).parse(source)
        #expect(ASTDump.template(template) == ASTDump.template(lax))
        #expect(template.warnings.map(\.kind) == [.limitExceeded(.parseDepth)])
    }

    private func nestedRange(depth: Int) -> String {
        (0..<depth).reduce("1") { inner, _ in "(\(inner)..1)" }
    }
}
