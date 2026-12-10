import Foundation
import Liquid
import Testing

/// The samples of the DocC landing page and of the Getting Started article.
@Suite("Catalog and Getting Started samples")
struct CatalogSampleTests {
    @Test func landingPage() throws {
        let environment = Environment()
        let template = try environment.parse("{% for post in posts %}{{ post.title }}{% endfor %}", name: "index")
        let output = try template.render(["posts": [["title": "Hello"], ["title": "Liquid"]]])
        // output == "HelloLiquid"
        #expect(template.name == "index")
        #expect(output == "HelloLiquid")
    }

    @Test func gettingStarted() throws {
        let environment = Environment()

        let source = """
            <h1>{{ page.title }}</h1>
            {% for section in page.sections %}
              <h2 id="{{ section.slug }}">{{ section.heading }}</h2>
            {% endfor %}
            """

        let template = try environment.parse(source, name: "docs/page")
        #expect(template.name == "docs/page")

        let html = try template.render([
            "page": [
                "title": "Installation",
                "sections": [["slug": "requirements", "heading": "Requirements"]],
            ]
        ])
        #expect(html.contains("<h1>Installation</h1>"))
        #expect(html.contains("<h2 id=\"requirements\">Requirements</h2>"))

        do {
            _ = try environment.parse("<ul>\n{% for tag in page.tags %}<li>{{ tag }}</li>\n", name: "docs/tags")
            Issue.record("expected a syntax error")
        } catch let error as LiquidError {
            print(error)
            #expect("\(error)" == "Liquid syntax error (docs/tags:2:1): 'for' tag was never closed")
            // Liquid syntax error (docs/tags:2:1): 'for' tag was never closed
        }

        let slugify = Filter(name: "slugify") { input, _ in
            guard case .string(let text) = input else {
                return input
            }
            return .string(text.lowercased().split(separator: " ").joined(separator: "-"))
        }

        let withFilters = Environment(filters: [slugify])
        let heading = try withFilters.parse("<h2 id=\"{{ section.heading | slugify }}\">", name: "docs/heading")
        #expect(heading.warnings.isEmpty)
        #expect(try heading.render(["section": ["heading": "Adding The Package"]]) == "<h2 id=\"adding-the-package\">")
        #expect(try slugify.function("Adding The Package", FilterArguments(), FilterContext()) == "adding-the-package")
        #expect(try slugify.function(3, FilterArguments(), FilterContext()) == 3)
        let unknown = thrownLiquidError { try environment.parse("{{ section.heading | slugify }}") }
        #expect(unknown?.kind == .undefinedFilter)
    }
}
