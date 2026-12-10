import Liquid
import Testing

/// The samples of the Extending article and of the extension API's documentation comments.
@Suite("Extending samples")
struct ExtendingSampleTests {
    @Test func customFilters() throws {
        let shout = Filter(name: "shout") { input, _ in
            guard case .string(let text) = input else {
                return input
            }
            return .string(text.uppercased())
        }
        let environment = Environment(filters: [shout])
        let output = try environment.parse("{{ product.title | shout }}").render(["product": ["title": "Hat"]])
        // output == "HAT"
        #expect(output == "HAT")
        #expect(try environment.parse("{{ 1 | shout }}").render() == "1")
    }

    @Test func filtersReadRegisters() throws {
        let greet = Filter(name: "greet") { input, _, context in
            let greeting = context.registers["greeting"] as? String ?? "Hello"
            guard case .string(let name) = input else {
                return input
            }
            return .string("\(greeting), \(name)")
        }
        let template = try Environment(filters: [greet]).parse("{{ user.name | greet }}")
        let options = RenderOptions(registers: ["greeting": "Bonjour"])
        let greeting = try template.render(["user": ["name": "Ada"]], options: options)
        // greeting == "Bonjour, Ada"
        #expect(greeting == "Bonjour, Ada")
        #expect(try template.render(["user": ["name": "Ada"]]) == "Hello, Ada")
        #expect(try template.render(["user": ["name": 1]]) == "1")
    }

    @Test func customTags() throws {
        let environment = try Environment(tags: [ShoutTag.self])
        let template = try environment.parse("{% shout product.title | append: '!' %}")
        let output = try template.render(["product": ["title": "Hat"]])
        // output == "HAT!"
        #expect(output == "HAT!")
        #expect(try environment.parse("{% shout 1 %}").render() == "")
    }

    @Test func loopsOverTheMarkupReadOrThrow() throws {
        let environment = try Environment(tags: [LabelsTag.self])
        let template = try environment.parse("{% labels 'sale', 'new', product.type %}")
        #expect(try template.render(["product": ["type": "hat"]]) == "sale new hat")
        let error = try #require(thrownLiquidError { try environment.parse("{% labels 'sale' 'new' %}") })
        #expect(error.message == "Expected ',' between labels")
        #expect(error.location?.column == 18)
    }

    @Test func breakEndsOnlyTheBlocksLoop() throws {
        let environment = try Environment(tags: [RepeatBlock.self])
        let source =
            "{% for i in (1..3) %}[{% repeat 3 %}{{ index }}{% if index == 2 %}{% break %}{% endif %}"
            + "{% endrepeat %}]{% endfor %}"
        #expect(try environment.parse(source).render() == "[12][12][12]")
        let skipped = "{% repeat 3 %}{% if index == 2 %}{% continue %}{% endif %}{{ index }}{% endrepeat %}"
        #expect(try environment.parse(skipped).render() == "13")
    }

    @Test func customBlocks() throws {
        let environment = try Environment(tags: [RepeatBlock.self])
        let template = try environment.parse("{% repeat 3 %}{{ index }}{% else %}none{% endrepeat %}")
        let output = try template.render()
        // output == "123"
        #expect(output == "123")
        #expect(try environment.parse("{% repeat 0 %}x{% else %}none{% endrepeat %}").render() == "none")
        #expect(try environment.parse("{% repeat 0 %}x{% endrepeat %}").render() == "")
        let twoElses = try #require(
            thrownLiquidError { try environment.parse("{% repeat 1 %}{% else %}{% else %}{% endrepeat %}") })
        #expect(twoElses.message == "repeat takes one else")
    }

    @Test func registers() throws {
        let site = try Environment(tags: [SiteNameTag.self]).parse("<title>{% site_name %}</title>")
        let title = try site.render(options: RenderOptions(registers: ["site_name": "Example"]))
        // title == "<title>Example</title>"
        #expect(title == "<title>Example</title>")
        #expect(try site.render() == "<title></title>")
    }

    @Test func readingMarkup() throws {
        let environment = try Environment(tags: [PaginateTag.self])
        let template = try environment.parse("{% paginate collection.products by 2 %}")
        #expect(try template.render(["collection": ["products": [1, 2, 3]]]) == "2")
        #expect(try template.render() == "")
        let error = thrownLiquidError { try environment.parse("{% paginate products 2 %}") }
        #expect(error?.message == "Expected 'by' in paginate")
        #expect(error?.location?.column == 22)
    }

    @Test func renderingThroughTheContext() throws {
        let environment = try Environment(tags: [SectionBlock.self])
        let template = try environment.parse("{% section page.title %}<p>{{ heading | size }}</p>{% endsection %}")
        #expect(try template.render(["page": ["title": "A & B"]]) == "<h2>A &amp; B</h2><p>5</p>")
    }
}
