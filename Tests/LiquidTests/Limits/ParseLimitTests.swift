import Liquid
import LiquidTestSupport
import Testing

@Suite("Parse limits")
struct ParseLimitTests {
    private func nested(_ open: String, _ close: String, depth: Int) -> String {
        String(repeating: open, count: depth) + String(repeating: close, count: depth)
    }

    @Test func sourceLargerThanTheLimitIsRejectedBeforeLexing() {
        let limits = LiquidLimits(maxSourceBytes: 10)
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
            try TestEnvironments.environment(limits: LiquidLimits(maxSourceBytes: 64)).parse(source)
        }
    }

    @Test func blockNestingAtTheLimitParsesAndOneDeeperFails() throws {
        let limits = LiquidLimits(maxParseDepth: 3)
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
        let limits = LiquidLimits(maxParseDepth: 4)
        #expect(throws: Never.self) { try TestEnvironments.environment(limits: limits).parse("{{ a[b[c[d]]] }}") }
        #expect(TestEnvironments.parseError("{{ a[b[c[d[e]]]] }}", limits: limits)?.kind == .limitExceeded(.parseDepth))
    }

    private func nestedRange(depth: Int) -> String {
        (0..<depth).reduce("1") { inner, _ in "(\(inner)..1)" }
    }
}
