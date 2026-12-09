import Liquid
import LiquidTestSupport
import Testing

@Suite("render and include")
struct PartialTagTests {
    @Test(arguments: [
        ("render 'card'", "render('card')"),
        ("render \"card\", title: a.b, size: 2", "render('card' title: a.b size: 2)"),
        ("render 'card' with product as item", "render('card' with product as item)"),
        (
            "render 'card' for products as product, featured: true",
            "render('card' for products as product featured: true)"
        ),
        ("render 'card' for products", "render('card' for products)"),
        ("render 'card' a: 1 b: 2", "render('card' a: 1 b: 2)"),
        ("render 'card', with: 1", "render('card' with: 1)"),
        ("render 'card' with: 1", "render('card' with: 1)"),
        ("include 'card'", "include('card')"),
        ("include name with x", "include(name with x)"),
        ("include page.template for items as item, n: 1", "include(page.template for items as item n: 1)"),
    ])
    func shapes(markup: String, expected: String) throws {
        #expect(try TestEnvironments.dump("{% \(markup) %}") == expected)
    }

    @Test(arguments: [
        ("{% render name %}", "Syntax error in tag 'render' - Template name must be a quoted string"),
        ("{% render %}", "Syntax error in tag 'render' - Template name must be a quoted string"),
        ("{% render 'a' as %}", "Expected a name but the markup ended"),
        ("{% render 'a' with %}", "Expected an expression but the markup ended"),
        ("{% render 'a' junk %}", "Expected an argument such as 'name: value' but found 'junk'"),
        ("{% include %}", "Expected an expression but the markup ended"),
    ])
    func errors(source: String, message: String) {
        #expect(TestEnvironments.parseError(source)?.message == message)
    }

    /// Shopify's lax `render` and `include` regexes, which lax and warn modes fall back to.
    @Test(arguments: [
        ("{% render 'a' junk %}", "render('a')"),
        ("{% render 'a' with %}", "render('a')"),
        ("{% render 'a' as %}", "render('a')"),
        ("{% render 'a' with b as c junk, d: 1 %}", "render('a' with b as c d: 1)"),
        ("{% render , 'a' for items as item size:2 extra %}", "render('a' for items as item size: 2)"),
        ("{% include 'a' junk %}", "include('a')"),
        ("{% include page.name with x junk n:1 %}", "include(page.name with x n: 1)"),
        ("{% include , 'a' for b as c ! %}", "include('a' for b as c)"),
    ])
    func laxModesRecover(source: String, expected: String) throws {
        #expect(TestEnvironments.parseError(source)?.kind == .syntax)
        #expect(try TestEnvironments.dump(source, .lax) == expected)
        #expect(try TestEnvironments.environment(.warn).parse(source).warnings.count == 1)
    }

    @Test func laxModesStillRequireAName() {
        #expect(
            TestEnvironments.parseError("{% render name %}", .lax)?.message
                == "Syntax error in tag 'render' - Template name must be a quoted string")
        #expect(
            TestEnvironments.parseError("{% render ! %}", .lax)?.message
                == "Syntax error in tag 'render' - Template name must be a quoted string")
        #expect(
            TestEnvironments.parseError("{% include %}", .lax)?.message
                == "Error in tag 'include' - Valid syntax: include '[template]' (with|for) [object|collection]")
    }
}
