import Liquid
import LiquidTestSupport
import Testing

@Suite("Conditions")
struct ConditionParsingTests {
    private func condition(_ markup: String, _ mode: SyntaxMode = .strict) throws -> String {
        try TestEnvironments.dump("{% if \(markup) %}{% endif %}", mode)
    }

    @Test(arguments: [
        ("a", "if(a){}"), ("a == 1", "if(a == 1){}"), ("a != 1", "if(a != 1){}"), ("a <> 1", "if(a != 1){}"),
        ("a < 1", "if(a < 1){}"), ("a > 1", "if(a > 1){}"), ("a <= 1", "if(a <= 1){}"), ("a >= 1", "if(a >= 1){}"),
        ("a contains 'x'", #"if(a contains "x"){}"#), ("a==b", "if(a == b){}"),
        ("a == empty", "if(a == empty){}"), ("a != blank", "if(a != blank){}"),
        ("(1..3) contains 2", "if((1..3) contains 2){}"),
    ])
    func comparisons(markup: String, expected: String) throws {
        #expect(try condition(markup) == expected)
    }

    @Test func logicalOperatorsStayFlatAndInOrder() throws {
        #expect(try condition("a and b or c") == "if(a and b or c){}")
        #expect(try condition("a == 1 or b contains 'x' and c") == #"if(a == 1 or b contains "x" and c){}"#)
    }

    @Test func longChainsDoNotNest() throws {
        let markup = (0..<5_000).map { "v\($0)" }.joined(separator: " and ")
        let template = try TestEnvironments.environment().parse("{% if \(markup) %}{% endif %}")
        guard case .if(let node) = template.nodes[0], let condition = node.branches[0].condition else {
            Issue.record("expected an if")
            return
        }
        #expect(condition.rest.count == 4_999)
    }

    @Test(arguments: [
        ("", "Expected an expression but the markup ended"),
        ("a ==", "Expected an expression but the markup ended"),
        ("a and", "Expected an expression but the markup ended"),
        ("a b", "Expected the end of the markup but found 'b'"),
        ("a = b", "Unexpected character '='"),
        ("(a or b)", "Expected '..' but found 'or'"),
    ])
    func malformedConditionsFailInStrictMode(markup: String, message: String) {
        #expect(TestEnvironments.parseError("{% if \(markup) %}{% endif %}")?.message == message)
    }

    @Test func containsIsAnOperatorOnlyBeforeWhitespace() throws {
        #expect(try condition("containsx") == "if(containsx){}")
        #expect(try TestEnvironments.dump("{{ a.contains}}") == "{{a.contains}}")
        #expect(TestEnvironments.parseError("{% if contains %}{% endif %}")?.kind == .syntax)
    }
}
