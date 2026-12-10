import Liquid
import LiquidTestSupport
import Testing

@Suite("assign, capture, echo, increment, decrement, cycle")
struct VariableTagTests {
    @Test func assign() throws {
        #expect(try TestEnvironments.dump("{% assign x = a.b | upcase %}") == "assign(x = a.b | upcase)")
        #expect(try TestEnvironments.dump("{% assign x=1 %}") == "assign(x = 1)")
        #expect(try TestEnvironments.dump("{% assign a.b[0]-c = 'v' %}") == #"assign(a.b[0]-c = "v")"#)
        #expect(try TestEnvironments.dump("{% assign x = %}") == "assign(x = nil)")
    }

    /// Shopify matches `(VariableSignature+)\s*=` anywhere in the markup, in every mode, and keeps parentheses in
    /// the name.
    @Test(arguments: [
        ("{% assign x y = 1 %}", "assign(y = 1)"),
        ("{% assign (a) = 1 %}", "assign((a) = 1)"),
        ("{% assign (a)(b) = 1 %}", "assign((a)(b) = 1)"),
        ("{% assign x(y = 1 %}", "assign(x(y = 1)"),
        ("{% assign ((a = 1 %}", "assign((a = 1)"),
        ("{% assign 'x' y= 1 %}", "assign(y = 1)"),
    ])
    func assignNamesAreShopifySignatures(source: String, expected: String) throws {
        for mode in [SyntaxMode.strict, .warn, .lax] {
            #expect(try TestEnvironments.dump(source, mode) == expected)
        }
    }

    @Test(arguments: [
        "{% assign %}", "{% assign x %}", "{% assign = 1 %}", "{% assign 'x' = 1 %}", "{% assign ( = 1 %}",
    ])
    func assignErrors(source: String) {
        #expect(
            TestEnvironments.parseError(source)?.message
                == "Syntax Error in 'assign' - Valid syntax: assign [var] = [source]")
        #expect(TestEnvironments.parseError(source, .lax) != nil)
    }

    @Test func assignValueErrorsAreSyntaxErrorsInStrictMode() {
        #expect(TestEnvironments.parseError("{% assign x = a b %}")?.kind == .syntax)
    }

    @Test func capture() throws {
        #expect(
            try TestEnvironments.dump("{% capture greeting %}Hi {{ name }}{% endcapture %}")
                == #"capture(greeting){"Hi " {{name}}}"#)
        #expect(try TestEnvironments.dump("{% capture 'quoted' %}{% endcapture %}") == "capture(quoted){}")
        #expect(try TestEnvironments.dump("{% capture my-var %}{% endcapture %}") == "capture(my-var){}")
        #expect(try TestEnvironments.dump("{% capture (a) %}{% endcapture %}") == "capture((a)){}")
        #expect(try TestEnvironments.dump("{% capture 'x' (y) z %}{% endcapture %}") == "capture(x){}")
    }

    @Test func captureErrors() {
        #expect(
            TestEnvironments.parseError("{% capture %}{% endcapture %}")?.message
                == "Syntax Error in 'capture' - Valid syntax: capture [var]")
        #expect(TestEnvironments.parseError("{% capture x %}")?.message == "'capture' tag was never closed")
        #expect(
            TestEnvironments.parseError("{% capture x %}{% else %}{% endcapture %}")?.message
                == "capture tag does not expect 'else' tag")
    }

    @Test func echo() throws {
        #expect(try TestEnvironments.dump("{% echo a | upcase %}") == "echo(a | upcase)")
        #expect(try TestEnvironments.dump("{% echo %}") == "echo(nil)")
    }

    @Test func counters() throws {
        #expect(
            try TestEnvironments.dump("{% increment count %}{% decrement  other %}")
                == "increment(count) decrement(other)")
        #expect(try TestEnvironments.dump("{% increment %}") == "increment()")
    }

    @Test func cycle() throws {
        #expect(try TestEnvironments.dump("{% cycle 'a', 'b', c %}") == #"cycle("a", "b", c)"#)
        #expect(try TestEnvironments.dump("{% cycle 'row': 'odd', 'even' %}") == #"cycle("row": "odd", "even")"#)
        #expect(try TestEnvironments.dump("{% cycle group: 1 %}") == "cycle(group: 1)")
        #expect(try TestEnvironments.dump("{% cycle 'one' %}") == #"cycle("one")"#)
    }

    /// Shopify's lax regexes skip empty values, so a trailing comma changes nothing; the strict grammar accepts one
    /// trailing comma, so warn mode records nothing for it.
    @Test func cycleAcceptsATrailingComma() throws {
        #expect(try TestEnvironments.dump("{% cycle 'a', %}") == #"cycle("a")"#)
        #expect(try TestEnvironments.dump("{% cycle g: 1, 2, %}") == "cycle(g: 1, 2)")
        #expect(try TestEnvironments.environment(.warn).parse("{% cycle 'a', %}").warnings.isEmpty)
        #expect(try TestEnvironments.dump("{% cycle 'a',, %}") == #"cycle("a")"#)
        #expect(try TestEnvironments.environment(.warn).parse("{% cycle 'a',, %}").warnings.count == 1)
        let source = #"{%- cycle "1", "2", -%}{%- cycle "1", "2" -%}{%- cycle "1", "2", -%}{%- cycle "1", -%}"#
        #expect(try TestEnvironments.environment().parse(source).render() == "1211")
    }

    @Test(arguments: [
        ("{% cycle 'a' 'b' %}", #"cycle("a")"#),
        ("{% cycle g: %}", "cycle(g: )"),
        ("{% cycle 'a' b, c d, , e %}", #"cycle("a", c, e)"#),
        ("{% cycle 'x,y' z %}", "cycle(x, y)"),
        ("{% cycle a:b:c, d %}", "cycle(a.b: c, d)"),
    ])
    func cycleIsReadWithShopifysLaxRegexesInEveryMode(source: String, expected: String) throws {
        #expect(try TestEnvironments.dump(source) == expected)
        #expect(try TestEnvironments.dump(source, .lax) == expected)
        let template = try TestEnvironments.environment(.warn).parse(source)
        #expect(template.warnings.count == 1)
    }

    @Test func cycleWithNothingFailsInEveryMode() {
        for mode in [SyntaxMode.strict, .warn, .lax] {
            #expect(TestEnvironments.parseError("{% cycle %}", mode)?.kind == .syntax)
            #expect(TestEnvironments.parseError("{% cycle , %}", mode)?.kind == .syntax)
        }
    }
}
