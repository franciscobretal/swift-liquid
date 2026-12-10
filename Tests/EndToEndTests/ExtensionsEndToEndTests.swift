import Liquid
import LiquidTestSupport
import Testing

/// Custom filters, tags, blocks and drops in whole templates, through the public API only.
@Suite("Extensions end to end")
struct ExtensionsEndToEndTests {
    private static let shout = Filter(name: "shout") { input, _ in
        guard case .string(let text) = input else {
            return input
        }
        return .string(text.uppercased() + "!")
    }

    private static let page = """
        <h1>{{ collection.title | shout }}</h1>
        {% chunk collection.products by 2 %}<div>{% for product in chunk %}<span>{{ product.title }}</span>{% endfor %}</div>
        {% else %}<p>No products.</p>
        {% endchunk %}<p>{% byline user %} ({{ user.size }} articles)</p>
        {% render 'footer', user: user %}
        """

    private static let partials = ["footer": "<footer>{% site %}, {{ user.first_name }}</footer>"]

    private func environment(limits: LiquidLimits = .default, partials: [String: String] = partials) throws
        -> Environment
    {
        try Environment(
            limits: limits, filters: [Self.shout], tags: [ChunkBlock.self, BylineTag.self, SiteTag.self],
            partials: Rendering.Partials(partials))
    }

    private func globals(products: Int = 3) -> [String: LiquidValue] {
        let products = (1...max(products, 1)).prefix(products).map { LiquidValue.object(["title": .string("P\($0)")]) }
        let user = UserDrop(name: "Ada <Lovelace>", articles: ["a", "b"])
        return ["collection": ["title": "Hats", "products": .array(products)], "user": .drop(AnyLiquidDrop(user))]
    }

    private let options = RenderOptions(registers: ["site_name": "Example"])

    @Test func aPageWithCustomFiltersTagsBlocksAndADrop() throws {
        let template = try environment().parse(Self.page, name: "collection")
        let expected = """
            <h1>HATS!</h1>
            <div><span>P1</span><span>P2</span></div>
            <div><span>P3</span></div>
            <p><span class="byline">by Ada &lt;Lovelace&gt;</span> (2 articles)</p>
            <footer>Example, Ada</footer>
            """
        #expect(try template.render(globals(), options: options) == expected)
        let empty = try template.render(globals(products: 0), options: options)
        #expect(empty.contains("<p>No products.</p>"))
    }

    @Test func errorsPointAtTheTag() throws {
        let environment = try environment()
        let parse = thrownLiquidError {
            try environment.parse("<ul>\n{% chunk products 2 %}{% endchunk %}", name: "list")
        }
        #expect(parse?.kind == .syntax)
        #expect(parse?.location?.templateName == "list")
        #expect(parse?.location?.line == 2)
        let template = try environment.parse("<ul>\n  {% chunk collection.products by 0 %}{% endchunk %}", name: "list")
        let render = thrownLiquidError { try template.render(globals(), options: options) }
        #expect(render?.kind == .argument)
        #expect(render?.message == "chunk size must be a positive integer")
        #expect(render?.location?.line == 2)
        #expect(render?.location?.column == 3)
        let footer = thrownLiquidError { try environment.parse("{% render 'footer' %}").render() }
        #expect(footer?.message == "no site name")
        #expect(footer?.location?.templateName == "footer")
    }

    @Test func namesAlreadyTakenAreRejected() {
        for tags: [any LiquidTag.Type] in [
            [ChunkBlock.self, ChunkBlock.self], [ChunkBlock.self, SiteTag.self, SiteTag.self],
        ] {
            let error = thrownLiquidError { try Environment(tags: tags) }
            #expect(error?.kind == .argument)
            #expect(error?.location == nil)
        }
    }

    @Test func breakAndContinueInsideABlock() throws {
        let source = """
            {% chunk collection.products by 1 %}{% if chunk[0].title == 'P2' %}{% continue %}{% endif %}\
            {% if chunk[0].title == 'P4' %}{% break %}{% endif %}{{ chunk[0].title }}{% endchunk %}
            """
        #expect(try environment().parse(source).render(globals(products: 5)) == "P1P3")
    }

    @Test func theSameTemplateRendersConcurrently() async throws {
        let template = try environment().parse(Self.page)
        let outputs = try await withThrowingTaskGroup(of: (Int, String).self) { group in
            for n in 0..<48 {
                group.addTask {
                    let options = RenderOptions(registers: ["site_name": "Site \(n)"])
                    return (n, try template.render(globals(products: n % 5), options: options))
                }
            }
            return try await group.reduce(into: [Int: String]()) { $0[$1.0] = $1.1 }
        }
        #expect(outputs.count == 48)
        for (n, output) in outputs {
            #expect(output.contains("<footer>Site \(n), Ada</footer>"))
            #expect(output.components(separatedBy: "<span>P").count - 1 == n % 5)
        }
    }

    @Test func everyLimitHoldsThroughCustomBlocks() throws {
        let many = globals(products: 400)
        let cases: [(LiquidLimits, String, LimitKind)] = [
            (
                LiquidLimits(maxOutputBytes: 1_000, maxRenderDuration: nil),
                "{% chunk collection.products by 1 %}{{ chunk }}{% endchunk %}",
                .outputBytes
            ),
            (
                LiquidLimits(maxLoopIterations: 100, maxRenderDuration: nil),
                "{% chunk collection.products by 1 %}{% endchunk %}",
                .loopIterations
            ),
            (
                LiquidLimits(maxRenderScore: 500, maxRenderDuration: nil),
                "{% chunk collection.products by 1 %}{% endchunk %}", .renderScore
            ),
            (
                LiquidLimits(maxAssignBytes: 100, maxRenderDuration: nil),
                "{% chunk collection.products by 1 %}{% capture all %}{{ all }}{{ chunk }}{% endcapture %}{% endchunk %}",
                .assignBytes
            ),
        ]
        for (limits, source, kind) in cases {
            let template = try environment(limits: limits).parse(source)
            #expect(thrownLiquidError { try template.render(many) }?.kind == .limitExceeded(kind), "\(kind)")
        }
        let late = RenderOptions(deadline: .now - .seconds(1))
        let slow = try environment().parse("{% chunk collection.products by 1 %}{{ chunk }}{% endchunk %}")
        let pastDeadline = thrownLiquidError { try slow.render(globals(products: 4_000), options: late) }
        #expect(pastDeadline?.kind == .limitExceeded(.deadline))
    }

    @Test func recursionThroughABlockStopsAtTheNestingLimit() throws {
        let partials = ["tree": "{% chunk items by 1 %}{% render 'tree', items: items %}{% endchunk %}"]
        let environment = try environment(
            limits: LiquidLimits(maxPartialDepth: 1_000, maxRenderDuration: nil), partials: partials)
        let error = thrownLiquidError {
            try environment.parse("{% render 'tree', items: list %}").render(["list": [1]])
        }
        #expect(error?.kind == .limitExceeded(.partialDepth))
    }
}
