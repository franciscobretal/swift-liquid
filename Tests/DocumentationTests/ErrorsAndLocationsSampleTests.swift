import Liquid
import Testing

func summary(of error: LiquidError) -> String {
    switch error.kind {
    case .syntax, .undefinedFilter:
        "The template has a mistake at \(error.location?.description ?? "an unknown place")."
    case .limitExceeded(let limit):
        "The template is too large or too complex (\(limit.rawValue))."
    default:
        "The template could not be used."
    }
}

/// The samples of the Errors and Locations article.
@Suite("Errors and locations samples")
struct ErrorsAndLocationsSampleTests {
    @Test func descriptionJoinsTheParts() {
        let error = #expect(throws: LiquidError.self) {
            try Environment().parse("<main>\n\n    {% if page.draft %}Draft", name: "docs/page")
        }
        #expect(error?.description == "Liquid syntax error (docs/page:3:5): 'if' tag was never closed")
    }

    @Test func summaries() {
        let location = TemplateLocation(templateName: "docs/page", line: 3, column: 5, offset: 12)
        #expect(
            summary(of: LiquidError(kind: .syntax, message: "", location: location))
                == "The template has a mistake at docs/page:3:5.")
        #expect(
            summary(of: LiquidError(kind: .limitExceeded(.outputBytes), message: "", location: nil))
                == "The template is too large or too complex (outputBytes).")
        #expect(
            summary(of: LiquidError(kind: .argument, message: "", location: nil)) == "The template could not be used.")
    }

    @Test func locations() throws {
        let environment = Environment()
        let source = "<h1>{{ page.title }}</h1>\n<p>{{ page.summary | }}</p>"

        do {
            _ = try environment.parse(source, name: "docs/page")
            Issue.record("expected a syntax error")
        } catch let error as LiquidError {
            if let location = error.location {
                print(location.templateName, location.line, location.column, location.offset)
                #expect([location.line, location.column, location.offset] == [2, 22, 47])
                // docs/page 2 22 47
            }
        }
    }

    @Test func columnsCountScalarsAndOffsetsCountBytes() {
        let error = #expect(throws: LiquidError.self) { try Environment().parse("é {% endif %}") }
        #expect(error?.location?.column == 3)
        #expect(error?.location?.offset == 3)
    }

    @Test func customTagErrors() throws {
        let withTags = try Environment(tags: [TableOfContentsTag.self])
        do {
            _ = try withTags.parse("<nav>\n  {% toc deep %}\n</nav>", name: "docs/layout")
            Issue.record("expected the tag to reject its markup")
        } catch let error as LiquidError {
            print(error)
            #expect(
                "\(error)" == "Liquid syntax error (docs/layout:2:3): toc takes a heading depth, such as {% toc 2 %}")
            // Liquid syntax error (docs/layout:2:3): toc takes a heading depth, such as {% toc 2 %}
        }
        #expect(throws: Never.self) { try withTags.parse("{% toc %}{% toc 2 %}") }
    }

    @Test func customTagNamesThatCannotBeUsed() {
        let delimiter = #expect(throws: LiquidError.self) { try Environment(tags: [ElseTag.self]) }
        #expect(delimiter?.kind == .argument)
        let twice = #expect(throws: LiquidError.self) {
            try Environment(tags: [TableOfContentsTag.self, TableOfContentsTag.self])
        }
        #expect(twice?.kind == .argument)
    }

    @Test(arguments: [
        ("{% if a %}", "'if' tag was never closed"),
        ("{% if a %}{% endunless %}", "'endunless' is not a valid delimiter for if tags. use endif"),
        ("{% shout %}", "Unknown tag 'shout'"),
        ("{{ a", "Variable '{{' was not properly terminated with '}}'"),
        ("{% if a", "Tag '{%' was not properly terminated with '%}'"),
        ("{% assign %}", "Syntax Error in 'assign' - Valid syntax: assign [var] = [source]"),
        ("{% for a %}{% endfor %}", "For loops require an 'in' clause"),
        ("{% render a %}", "Syntax error in tag 'render' - Template name must be a quoted string"),
    ])
    func messagesThatFollowShopify(source: String, message: String) {
        let error = #expect(throws: LiquidError.self) { try Environment().parse(source) }
        #expect(error?.message == message)
    }
}

private struct ElseTag: LiquidTag {
    static let name = "else"

    static func parse(markup: String, location: TemplateLocation, environment: Environment) throws -> any LiquidNode {
        TableOfContentsTag.Node(depth: 1)
    }
}
