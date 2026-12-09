import Liquid
import LiquidTestSupport
import Testing

@Suite("for")
struct ForTagTests {
    @Test(arguments: [
        ("item in items", "for(item in items){}"),
        ("i in (1..5)", "for(i in (1..5)){}"),
        ("i in (1..n.size) reversed", "for(i in (1..n.size) reversed){}"),
        ("p in products limit: 3 offset: 2", "for(p in products limit: 3 offset: 2){}"),
        ("p in products, limit: 3, offset: continue", "for(p in products limit: 3 offset: continue){}"),
        ("p in products reversed offset: n", "for(p in products reversed offset: n){}"),
        ("p in a.b[0]", "for(p in a.b[0]){}"),
        ("p in 'abc'", #"for(p in "abc"){}"#),
    ])
    func headers(markup: String, expected: String) throws {
        #expect(try TestEnvironments.dump("{% for \(markup) %}{% endfor %}") == expected)
    }

    /// Shopify's strict `for` takes a comma before each attribute and rejects one after the last; lax takes both.
    @Test func commasBetweenAttributes() throws {
        let leading = "{% for i in (1..6), limit: 4, offset: 2 %}{% endfor %}"
        let trailing = "{% for i in (1..6) limit: 4, offset: 2, %}{% endfor %}"
        #expect(try TestEnvironments.dump(leading) == "for(i in (1..6) limit: 4 offset: 2){}")
        #expect(
            TestEnvironments.parseError(trailing)?.message
                == "Invalid attribute in for loop. Valid attributes are limit and offset")
        for mode in [SyntaxMode.lax, .warn] {
            #expect(try TestEnvironments.dump(leading, mode) == "for(i in (1..6) limit: 4 offset: 2){}")
            #expect(try TestEnvironments.dump(trailing, mode) == "for(i in (1..6) limit: 4 offset: 2){}")
        }
        let warned = try TestEnvironments.environment(.warn).parse(trailing)
        #expect(warned.warnings.count == 1)
    }

    @Test func elseBodyAndASecondElseReplacesTheFirst() throws {
        #expect(try TestEnvironments.dump("{% for a in b %}x{% else %}y{% endfor %}") == #"for(a in b){"x"}else{"y"}"#)
        #expect(
            try TestEnvironments.dump("{% for a in b %}x{% else %}y{% else %}z{% endfor %}")
                == #"for(a in b){"x"}else{"z"}"#)
    }

    @Test func breakAndContinue() throws {
        let source = "{% for a in b %}{% break %}{% continue %}{% endfor %}"
        #expect(try TestEnvironments.dump(source) == "for(a in b){break continue}")
    }

    @Test func continueKeyIsVariableAndCollectionAsWritten() throws {
        let template = try TestEnvironments.environment().parse("{% for item in site.items limit: 2 %}{% endfor %}")
        guard case .for(let node) = template.nodes[0] else {
            Issue.record("expected a for")
            return
        }
        #expect(node.continueKey == "item-site.items")
    }

    @Test(arguments: [
        ("{% for %}{% endfor %}", "Expected a name but the markup ended"),
        ("{% for a %}{% endfor %}", "For loops require an 'in' clause"),
        ("{% for a on b %}{% endfor %}", "For loops require an 'in' clause"),
        ("{% for a in %}{% endfor %}", "Expected an expression but the markup ended"),
        ("{% for a in b sorted %}{% endfor %}", "Invalid attribute in for loop. Valid attributes are limit and offset"),
        ("{% for a in b limit 2 %}{% endfor %}", "Expected ':' but found '2'"),
        ("{% for a in b limit: 2 3 %}{% endfor %}", "Expected the end of the markup but found '3'"),
        ("{% for a in b %}", "'for' tag was never closed"),
        ("{% for a in b %}{% elsif %}{% endfor %}", "Unknown tag 'elsif'"),
        ("{% for a in b %}{% else %}{% endif %}", "'endif' is not a valid delimiter for for tags. use endfor"),
    ])
    func errors(source: String, message: String) {
        #expect(TestEnvironments.parseError(source)?.message == message)
    }
}
