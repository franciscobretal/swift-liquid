import Liquid
import LiquidTestSupport
import Testing

@Suite("case")
struct CaseTagTests {
    @Test func whenValuesWithCommasAndOr() throws {
        let source = "{% case x %}{% when 1 %}a{% when 2, 3 or 'b' %}b{% else %}c{% endcase %}"
        #expect(try TestEnvironments.dump(source) == #"case(x){when(1){"a"} when(2, 3, "b"){"b"} else{"c"}}"#)
    }

    @Test func blocksKeepTheirOrderIncludingElseBeforeWhen() throws {
        let source = "{% case x %}{% else %}e{% when 1 %}a{% else %}f{% endcase %}"
        #expect(try TestEnvironments.dump(source) == #"case(x){else{"e"} when(1){"a"} else{"f"}}"#)
    }

    @Test func contentBeforeTheFirstWhenIsDiscarded() throws {
        let source = "{% case x %}junk{% assign y = 1 %}{% when 1 %}a{% endcase %}"
        #expect(try TestEnvironments.dump(source) == #"case(x){when(1){"a"}}"#)
    }

    @Test func caseWithNoBlocks() throws {
        #expect(try TestEnvironments.dump("{% case x.y %}{% endcase %}") == "case(x.y){}")
    }

    /// Shopify reads `case` and `when` with its lax regexes in strict mode too: the first quoted fragment, and
    /// `when` values up to the first that no `,` or `or` follows.
    @Test(arguments: [
        ("{% case x y %}{% endcase %}", "case(x){}"),
        ("{% case x | upcase %}{% endcase %}", "case(x){}"),
        ("{% case x %}{% when 1 2 %}{% endcase %}", "case(x){when(1){}}"),
        ("{% case x %}{% when 1, 2 3 %}{% endcase %}", "case(x){when(1, 2){}}"),
        ("{% case x %}{% when 1 or 2 junk or 3 %}{% endcase %}", "case(x){when(1, 2){}}"),
    ])
    func extraMarkupIsIgnoredInEveryMode(source: String, expected: String) throws {
        for mode in [SyntaxMode.strict, .warn, .lax] {
            #expect(try TestEnvironments.dump(source, mode) == expected)
        }
        #expect(try TestEnvironments.environment(.warn).parse(source).warnings.count == 1)
        #expect(try TestEnvironments.environment(.strict).parse(source).warnings.isEmpty)
    }

    @Test func errors() {
        #expect(TestEnvironments.parseError("{% case %}{% endcase %}")?.kind == .syntax)
        #expect(TestEnvironments.parseError("{% case x %}{% when %}{% endcase %}")?.kind == .syntax)
        #expect(TestEnvironments.parseError("{% case x %}{% elsif %}{% endcase %}")?.message == "Unknown tag 'elsif'")
        #expect(TestEnvironments.parseError("{% case x %}{% when 1 %}")?.message == "'case' tag was never closed")
        #expect(
            TestEnvironments.parseError("{% case x %}{% endif %}")?.message
                == "'endif' is not a valid delimiter for case tags. use endcase")
    }
}
