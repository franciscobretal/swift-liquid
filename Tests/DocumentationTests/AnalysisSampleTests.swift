import Liquid
import Testing

/// The samples of the Analysis article, of the analysis API's documentation comments and of the README.
@Suite("Analysis samples")
struct AnalysisSampleTests {
    @Test func analysingATemplate() throws {
        let source =
            "{% assign title = article.title | upcase %}<h1>{{ title }}</h1>"
            + "{% render 'byline', author: article.author %}"
        let template = try Environment().parse(source)
        let analysis = template.analyze()
        let globals = analysis.globals.map(\.lookup.description)
        // globals == ["article.title", "article.author"]
        #expect(globals == ["article.title", "article.author"])
        let locals = analysis.locals.map(\.lookup.description)
        // locals == ["title"]
        #expect(locals == ["title"])
        let filters = analysis.filters.map(\.name)
        // filters == ["upcase"]
        #expect(filters == ["upcase"])
        let partials = analysis.partials.map(\.name)
        // partials == ["byline"]
        #expect(partials == ["byline"])
    }

    @Test func expressionSummaries() throws {
        let template = try Environment().parse("{% render 'price', amount: product.price, currency: 'EUR' %}")
        let arguments = template.analyze().partials[0].arguments
        // arguments.map(\.name) == ["amount", "currency"]
        // arguments[0].value.kind == .variable(VariableLookup([.key("product"), .key("price")]))
        // arguments[1].value.kind == .literal("EUR")
        #expect(arguments.map(\.name) == ["amount", "currency"])
        #expect(arguments[0].value.kind == .variable(VariableLookup([.key("product"), .key("price")])))
        #expect(arguments[1].value.kind == .literal("EUR"))
    }

    @Test func followingPartialsFromTheAnalyzeComment() throws {
        struct InMemoryPartials: PartialSource {
            let sources: [String: String]

            func partial(named name: String) throws -> PartialContent? {
                sources[name].map(PartialContent.source)
            }
        }

        let partials = InMemoryPartials(sources: ["byline": "By {{ author.name }} on {{ site.name }}"])
        let environment = Environment(partials: partials)
        let page = try environment.parse("{% render 'byline', author: article.author %}", name: "article")
        let analysis = page.analyze(followingPartials: true)
        let globals = analysis.globals.map { "\($0.location.templateName): \($0.lookup)" }
        // globals == ["article: article.author", "byline: site.name"]
        #expect(globals == ["article: article.author", "byline: site.name"])
    }

    @Test func aVisitorFindsTags() throws {
        struct DeprecatedTagFinder: TemplateVisitor {
            var found: [TemplateLocation] = []

            mutating func visit(_ node: SyntaxNode) -> VisitAction {
                if node.kind == .tag, node.name == "include" {
                    found.append(node.location)
                }
                return .visitChildren
            }
        }

        var finder = DeprecatedTagFinder()
        try Environment().parse("{% if user %}{% include 'greeting' %}{% endif %}").walk(&finder)
        // finder.found.map(\.column) == [14]
        #expect(finder.found.map(\.column) == [14])
    }

    @Test func aNodeDeclaresTheVariablesOfItsBody() throws {
        let template = try Environment(tags: [CountdownBlock.self])
            .parse("{% countdown start %}{{ remaining }}{{ label }} {% endcountdown %}")
        #expect(try template.render(["start": 3, "label": "!"]) == "3! 2! 1! ")
        let analysis = template.analyze()
        #expect(analysis.globals.map(\.lookup.description) == ["start", "label"])
        #expect(analysis.locals.map(\.lookup.description) == ["remaining"])
        #expect(try template.render(["start": 0]) == "")
    }

    @Test func checkingPartialArguments() throws {
        let expected: [String: Set<String>] = ["product-card": ["product", "show_price"]]
        let template = try Environment().parse(
            "{% for product in collection.products %}{% render 'product-card', product: product, show_vendor: true %}"
                + "{% endfor %}")
        let unexpected = template.analyze().partials.flatMap { partial in
            partial.arguments.filter { !(expected[partial.name ?? ""] ?? []).contains($0.name) }.map(\.name)
        }
        // unexpected == ["show_vendor"]
        #expect(unexpected == ["show_vendor"])
    }

    @Test func followingPartials() throws {
        struct Snippets: PartialSource {
            let sources: [String: String]

            func partial(named name: String) throws -> PartialContent? {
                sources[name].map(PartialContent.source)
            }
        }

        let snippets = Snippets(sources: ["byline": "By {{ author.name }} on {{ site.name }}"])
        let page = try Environment(partials: snippets).parse(
            "{% render 'byline', author: article.author %}", name: "article")
        let followed = page.analyze(followingPartials: true)
        let reads = followed.variables.map { read in
            "\(read.location.templateName): \(read.lookup) \(read.isGlobal ? "global" : "local")"
        }
        // reads == ["article: article.author global", "byline: author.name local", "byline: site.name global"]
        #expect(reads == ["article: article.author global", "byline: author.name local", "byline: site.name global"])
    }

    @Test func customTagsAddMeaning() throws {
        let remembering = try Environment(tags: [RememberTag.self])
            .parse("{% remember greeting = user.first_name | prepend: 'Hi ' %}{{ greeting }}")
        let remembered = remembering.analyze()
        let globalReads = remembered.globals.map(\.lookup.description)
        // globalReads == ["user.first_name"]
        #expect(globalReads == ["user.first_name"])
        let localReads = remembered.locals.map(\.lookup.description)
        // localReads == ["greeting"]
        #expect(localReads == ["greeting"])
        #expect(try remembering.render(["user": ["first_name": "Ada"]]) == "Hi Ada")
        #expect(thrownLiquidError { try Environment(tags: [RememberTag.self]).parse("{% remember %}") } != nil)
    }

    @Test func aVisitorBansAFilter() throws {
        struct FilterBan: TemplateVisitor {
            let banned: Set<String>
            var violations: [String] = []

            mutating func visit(_ node: SyntaxNode) -> VisitAction {
                for expression in node.expressions {
                    for filter in expression.filters where banned.contains(filter) {
                        violations.append("\(filter) at \(node.location)")
                    }
                }
                return .visitChildren
            }
        }

        var ban = FilterBan(banned: ["url_decode"])
        try Environment().parse("{% if page %}\n{{ page.query | url_decode }}{% endif %}", name: "search").walk(&ban)
        // ban.violations == ["url_decode at search:2:1"]
        #expect(ban.violations == ["url_decode at search:2:1"])
    }

    @Test func readmeChecksATemplate() throws {
        struct Snippets: PartialSource {
            let sources: [String: String]

            func partial(named name: String) throws -> PartialContent? {
                sources[name].map(PartialContent.source)
            }
        }

        let environment = Environment(partials: Snippets(sources: ["byline": "By {{ author.name }}"]))
        let post = try environment.parse(
            "<h1>{{ post.title | escape }}</h1>{% for tag in post.tags %}{{ tag }}{% endfor %}{% render 'byline', author: post.author %}",
            name: "post")
        let report = post.analyze(followingPartials: true)
        let globals = report.globals.map(\.lookup.description)
        // globals == ["post.title", "post.tags", "post.author"]
        #expect(globals == ["post.title", "post.tags", "post.author"])
        let arguments = report.partials.map { "\($0.name ?? "?")(\($0.arguments.map(\.name).joined(separator: ", ")))" }
        // arguments == ["byline(author)"]
        #expect(arguments == ["byline(author)"])
        let filters = report.filters.map(\.name)
        // filters == ["escape"]
        #expect(filters == ["escape"])
        #expect(report.problems.isEmpty)
    }
}
