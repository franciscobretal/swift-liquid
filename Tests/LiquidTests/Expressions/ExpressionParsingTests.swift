import Liquid
import LiquidTestSupport
import Testing

@Suite("Expressions")
struct ExpressionParsingTests {
    private func output(_ markup: String, _ mode: SyntaxMode = .strict) throws -> String {
        try TestEnvironments.dump("{{ \(markup) }}", mode)
    }

    @Test(arguments: [
        ("'single'", #"{{"single"}}"#), (#""double""#, #"{{"double"}}"#), ("''", #"{{""}}"#),
        ("42", "{{42}}"), ("-7", "{{-7}}"), ("1.5", "{{1.5}}"), ("-0.25", "{{-0.25}}"),
        ("true", "{{true}}"), ("false", "{{false}}"), ("nil", "{{nil}}"), ("null", "{{nil}}"),
        ("empty", "{{empty}}"), ("blank", "{{blank}}"), ("", "{{nil}}"), ("   ", "{{nil}}"),
    ])
    func literals(markup: String, expected: String) throws {
        #expect(try output(markup) == expected)
    }

    @Test func integersThatOverflowBecomeDoubles() throws {
        #expect(try output("99999999999999999999") == "{{1e+20}}")
        #expect(try output("-9223372036854775808") == "{{-9223372036854775808}}")
    }

    @Test(arguments: [
        ("a", "{{a}}"), ("a.b.c", "{{a.b.c}}"), ("a[0]", "{{a[0]}}"), ("a[-1]", "{{a[-1]}}"),
        ("a['b c']", "{{a.b c}}"), (#"a["b"].c"#, "{{a.b.c}}"), ("a[b.c]", "{{a[b.c]}}"),
        ("['key'].x", "{{key.x}}"), ("[a][0]", "{{[a][0]}}"), ("a.size", "{{a.size}}"),
        ("a.first.last", "{{a.first.last}}"), ("a-b.c?", "{{a-b.c?}}"), ("true.x", "{{true.x}}"),
        ("a[1.5]", "{{a[1.5]}}"), ("a[(1..2)]", "{{a[(1..2)]}}"),
    ])
    func paths(markup: String, expected: String) throws {
        #expect(try output(markup) == expected)
    }

    @Test(arguments: [
        ("(1..5)", "{{(1..5)}}"), ("( 1 .. 5 )", "{{(1..5)}}"), ("(a..b.size)", "{{(a..b.size)}}"),
        ("(-3..-1)", "{{(-3..-1)}}"), ("(1.5..2)", "{{(1.5..2)}}"), ("((1..2)..3)", "{{((1..2)..3)}}"),
    ])
    func ranges(markup: String, expected: String) throws {
        #expect(try output(markup) == expected)
    }

    @Test func filterChains() throws {
        #expect(try output("a | upcase") == "{{a | upcase}}")
        #expect(try output("a | upcase | downcase") == "{{a | upcase | downcase}}")
        #expect(try output("a | truncate: 10, '...'") == #"{{a | truncate: 10, "..."}}"#)
        #expect(try output("a | date: format: 'x', 1") == #"{{a | date: 1, format: "x"}}"#)
        #expect(try output("a | default: b.c, allow_false: true") == "{{a | default: b.c, allow_false: true}}")
        #expect(try output("'x' | append: (1..2)") == #"{{"x" | append: (1..2)}}"#)
    }

    @Test func filterCallsKnowWhereTheyAre() throws {
        let template = try TestEnvironments.environment().parse("\n  {{ a | upcase }}")
        guard case .output(let output) = template.nodes[1] else {
            Issue.record("expected an output")
            return
        }
        #expect(output.sourceOffset == 3)
        #expect(output.value.filters[0].sourceOffset == 10)
    }

    @Test(arguments: [
        ("a b", "Expected the end of the markup but found 'b'"),
        ("a |", "Expected a filter name but the markup ended"),
        ("a | 1", "Expected a filter name but found '1'"),
        ("a | upcase:", "Expected an expression but the markup ended"),
        ("a | truncate: 1,", "Expected an expression but the markup ended"),
        ("a.", "Expected a name but the markup ended"),
        ("a.1", "Expected a name but found '1'"),
        ("a[1", "Expected ']' but the markup ended"),
        ("(1..", "Expected an expression but the markup ended"),
        ("(1 2)", "Expected '..' but found '2'"),
        ("(1..2", "Expected ')' but the markup ended"),
        ("'open", "Unexpected character '''"),
        ("a = b", "Unexpected character '='"),
        ("a ! b", "Unexpected character '!'"),
        ("@", "Unexpected character '@'"),
        ("-", "Expected an expression but found '-'"),
        ("a?b", "Expected the end of the markup but found 'b'"),
        ("?", "Expected an expression but found '?'"),
        ("a == b", "Expected the end of the markup but found '=='"),
        ("a .. b", "Expected the end of the markup but found '..'"),
        ("a)", "Expected the end of the markup but found ')'"),
        ("a]", "Expected the end of the markup but found ']'"),
        ("a:", "Expected the end of the markup but found ':'"),
        ("a,", "Expected the end of the markup but found ','"),
        ("1.", "Expected the end of the markup but found '.'"),
    ])
    func malformedMarkupIsASyntaxErrorInStrictMode(markup: String, message: String) {
        let error = TestEnvironments.parseError("{{ \(markup) }}")
        #expect(error?.kind == .syntax)
        #expect(error?.message == message)
    }

    @Test func errorsPointAtTheOffendingToken() throws {
        let error = try #require(TestEnvironments.parseError("line one\n{{ a |\n   upcase: ] }}"))
        #expect(error.location?.line == 3)
        #expect(error.location?.column == 12)
        #expect(error.location?.templateName == "test")
    }

    @Test func undefinedFiltersAreErrorsInStrictMode() throws {
        let error = try #require(TestEnvironments.parseError("{{ a | nope }}"))
        #expect(error.kind == .undefinedFilter)
        #expect(error.message == "Undefined filter 'nope'")
        #expect(error.location?.column == 8)
    }

    @Test func undefinedFiltersPassThroughInLaxMode() throws {
        #expect(try output("a | nope: 1 | upcase", .lax) == "{{a | !nope: 1 | upcase}}")
    }

    @Test func undefinedFiltersWarnInWarnMode() throws {
        let template = try TestEnvironments.environment(.warn).parse("{{ a | nope }}{{ b | nope }}")
        #expect(ASTDump.template(template) == "{{a | !nope}} {{b | !nope}}")
        #expect(template.warnings.map(\.kind) == [.undefinedFilter, .undefinedFilter])
    }
}
