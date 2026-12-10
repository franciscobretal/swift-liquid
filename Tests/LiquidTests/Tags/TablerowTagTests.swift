import Liquid
import LiquidTestSupport
import Testing

@Suite("tablerow")
struct TablerowTagTests {
    @Test func attributes() throws {
        let source = "{% tablerow p in products cols: 3, limit: 4 offset: 1 %}{{ p }}{% endtablerow %}"
        #expect(try TestEnvironments.dump(source) == "tablerow(p in products cols: 3 limit: 4 offset: 1){{{p}}}")
        #expect(try TestEnvironments.dump("{% tablerow i in (1..3) %}{% endtablerow %}") == "tablerow(i in (1..3)){}")
    }

    /// Shopify ignores an unknown attribute in strict mode too; warn mode records it, in Shopify's words.
    @Test func unknownAttributesAreIgnoredAndWarnedAbout() throws {
        let source = "{% tablerow p in products rows: 2 %}{% endtablerow %}"
        #expect(try TestEnvironments.dump(source) == "tablerow(p in products){}")
        #expect(try TestEnvironments.dump(source, .lax) == "tablerow(p in products){}")
        let template = try TestEnvironments.environment(.warn).parse(source)
        #expect(
            template.warnings.map(\.message) == [
                "Invalid attribute 'rows' in tablerow loop. Valid attributes are cols, limit, offset, and range"
            ])
    }

    /// Shopify accepts a `range` attribute in every mode and ignores it.
    @Test func theRangeAttributeIsAcceptedAndIgnored() throws {
        let source = "{% tablerow i in (1..2) range: (1..10) %}{{ i }}{% endtablerow %}"
        let expected = "<tr class=\"row1\">\n<td class=\"col1\">1</td><td class=\"col2\">2</td></tr>\n"
        #expect(try TestEnvironments.dump(source) == "tablerow(i in (1..2)){{{i}}}")
        #expect(
            try TestEnvironments.dump("{% tablerow i in c range: 1, cols: 2 %}{% endtablerow %}")
                == "tablerow(i in c cols: 2){}")
        #expect(try TestEnvironments.environment(.strict).parse(source).render() == expected)
        #expect(try TestEnvironments.environment(.lax).parse(source).render() == expected)
        #expect(
            try TestEnvironments.environment(.warn).parse("{% tablerow i in c range %}{% endtablerow %}").warnings.count
                == 1)
    }

    @Test(arguments: [
        (
            "{% tablerow p %}{% endtablerow %}",
            "Syntax Error in 'table_row loop' - Valid syntax: table_row [item] in [collection] cols=3"
        ),
        ("{% tablerow p in c %}", "'tablerow' tag was never closed"),
        ("{% tablerow p in c %}{% else %}{% endtablerow %}", "tablerow tag does not expect 'else' tag"),
    ])
    func errors(source: String, message: String) {
        #expect(TestEnvironments.parseError(source)?.message == message)
        #expect(TestEnvironments.parseError(source, .lax)?.message == message)
    }

    /// Shopify's lax `tablerow`, which it reads in strict mode too: the leftmost `(\w+)\s+in\s+(QuotedFragment+)`, then
    /// every `name: value` anywhere.
    @Test(arguments: [
        ("{% tablerow p in c cols %}{% endtablerow %}", "tablerow(p in c){}"),
        ("{% tablerow , p in c cols:2 junk %}{% endtablerow %}", "tablerow(p in c cols: 2){}"),
        ("{% tablerow -x p in c, limit: 1, %}{% endtablerow %}", "tablerow(p in c limit: 1){}"),
        (
            "{% tablerow p in (1..3) offset:1 cols: 2 more %}{% endtablerow %}",
            "tablerow(p in (1..3) cols: 2 offset: 1){}"
        ),
    ])
    func everyModeReadsShopifysLaxRegexes(source: String, expected: String) throws {
        #expect(try TestEnvironments.dump(source) == expected)
        #expect(try TestEnvironments.dump(source, .lax) == expected)
        #expect(try TestEnvironments.environment(.warn).parse(source).warnings.count == 1)
    }

    @Test(arguments: [
        "{% tablerow p %}{% endtablerow %}", "{% tablerow in c %}{% endtablerow %}",
        "{% tablerow p in %}{% endtablerow %}",
    ])
    func laxModesStillRejectAMissingDeclaration(source: String) {
        #expect(
            TestEnvironments.parseError(source, .lax)?.message
                == "Syntax Error in 'table_row loop' - Valid syntax: table_row [item] in [collection] cols=3")
    }
}
