import Liquid
import LiquidTestSupport
import Testing

/// Custom tags that render partials, blocks that keep their bodies as written, and a tag type registered under
/// several names, in whole templates through the public API only.
@Suite("Components end to end")
struct ComponentsEndToEndTests {
    private static let page = """
        <h1>{{ collection.title }}</h1>
        <ul>{% for product in collection.products %}{% card 'product', product: product, position: forloop.index %}{% endfor %}</ul>
        {% highlight 'liquid' %}{{ product.title | upcase }}{% endhighlight %}
        """

    private static let partials = [
        "cards/product": "<li>{{ position }}. {{ product.title }}{% card 'price', amount: product.price %}</li>",
        "cards/price": " ({{ amount }}){% code 'text' %}{{ amount }}{% endcode %}",
        "cards/menu":
            "<li>{{ item.title }}{% for child in item.children %}{% card 'menu', item: child %}{% endfor %}</li>",
    ]

    private func environment(limits: LiquidLimits = .default) throws -> Environment {
        try Environment(
            limits: limits, tags: ["card": CardTag.self, "code": CodeBlock.self, "highlight": CodeBlock.self],
            partials: Rendering.Partials(Self.partials))
    }

    private let globals: [String: LiquidValue] = [
        "collection": [
            "title": "Hats",
            "products": [["title": "Cap <b>", "price": 10], ["title": "Beret", "price": 12]],
        ]
    ]

    @Test func aPageOfComponentsAndCode() throws {
        let output = try environment().parse(Self.page, name: "collection").render(globals)
        let expected = """
            <h1>Hats</h1>
            <ul><li>1. Cap &lt;b&gt; (10)<pre><code class="language-text">{{ amount }}</code></pre></li>\
            <li>2. Beret (12)<pre><code class="language-text">{{ amount }}</code></pre></li></ul>
            <pre><code class="language-liquid">{{ product.title | upcase }}</code></pre>
            """
        #expect(output == expected)
    }

    @Test func analysisFollowsTheComponentsAndSkipsTheCode() throws {
        let analysis = try environment().parse(Self.page, name: "collection").analyze(followingPartials: true)
        #expect(analysis.problems.isEmpty)
        #expect(analysis.partials.map(\.name) == ["cards/product", "cards/price"])
        #expect(analysis.partials.first?.arguments.map(\.name) == ["product", "position"])
        #expect(analysis.globals.map(\.lookup.description) == ["collection.title", "collection.products"])
        #expect(Set(analysis.tags.map(\.name)) == ["for", "card", "highlight", "code"])
        #expect(analysis.filters.isEmpty)
    }

    @Test func recursiveComponentsStopAtThePartialDepth() throws {
        var item: LiquidValue = ["title": "leaf", "children": []]
        for level in 0..<10 {
            item = ["title": .string("level \(level)"), "children": [item]]
        }
        let template = try environment(limits: LiquidLimits(maxPartialDepth: 4)).parse("{% card 'menu', item: menu %}")
        let error = thrownLiquidError { try template.render(["menu": item]) }
        #expect(error?.kind == .limitExceeded(.partialDepth))
        #expect(error?.location?.templateName == "cards/menu")
        let shallow: LiquidValue = ["title": "top", "children": [["title": "child", "children": []]]]
        #expect(try template.render(["menu": shallow]) == "<li>top<li>child</li></li>")
    }

    @Test func outputAndScoreLimitsHoldThroughComponents() throws {
        let many = LiquidValue.array(Array(repeating: ["title": "Hat", "price": 1], count: 2_000))
        let collection: [String: LiquidValue] = ["collection": ["title": "All", "products": many]]
        let small = try environment(limits: LiquidLimits(maxOutputBytes: 1_000)).parse(Self.page)
        #expect(thrownLiquidError { try small.render(collection) }?.kind == .limitExceeded(.outputBytes))
        let cheap = try environment(limits: LiquidLimits(maxRenderScore: 5_000)).parse(Self.page)
        #expect(thrownLiquidError { try cheap.render(collection) }?.kind == .limitExceeded(.renderScore))
    }

    @Test func oneTypeUnderSeveralNamesClosesEachWithItsOwnEndTag() throws {
        let environment = try environment()
        let source = "{% code 'a' %}{% endhighlight %}{% endcode %}{% highlight 'b' %}{% endcode %}{% endhighlight %}"
        let expected =
            "<pre><code class=\"language-a\">{% endhighlight %}</code></pre>"
            + "<pre><code class=\"language-b\">{% endcode %}</code></pre>"
        #expect(try environment.parse(source).render() == expected)
        let error = thrownLiquidError { try environment.parse("x\n{% highlight 'a' %}") }
        #expect(error?.message == "'highlight' tag was never closed")
        #expect(error?.location?.line == 2)
    }

    @Test func namesThatClashAreRejected() {
        let error = thrownLiquidError { try Environment(tags: ["code": CodeBlock.self, "endcode": CardTag.self]) }
        #expect(error?.kind == .argument)
        #expect(error?.message == "Two custom tags are named 'endcode'")
    }

    @Test func aTemplateOfComponentsRendersConcurrently() async throws {
        let template = try environment().parse(Self.page)
        let expected = try template.render(globals)
        let globals = self.globals
        let outputs = try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<16 {
                group.addTask { try template.render(globals) }
            }
            return try await group.reduce(into: []) { $0.append($1) }
        }
        #expect(outputs.allSatisfy { $0 == expected })
    }
}
