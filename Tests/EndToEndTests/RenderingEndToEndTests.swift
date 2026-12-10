import Foundation
import Liquid
import LiquidTestSupport
import Testing

/// Whole templates rendered through the public API only: `Environment` → `parse` → `render`.
@Suite("Rendering end to end")
struct RenderingEndToEndTests {
    private func globals() throws -> [String: LiquidValue] {
        let data = try JSONDecoder().decode([String: LiquidValue].self, from: Data(RenderFixtures.json.utf8))
        return data
    }

    private func environment(
        limits: LiquidLimits = .default, partials: [String: String] = RenderFixtures.partials
    ) throws -> Environment {
        try Environment(
            limits: limits, filters: [RenderFixtures.initials], tags: [CopyrightTag.self],
            partials: RenderFixtures.Partials(sources: partials))
    }

    @Test func aLayoutWithPartialsAndRenderArguments() throws {
        let template = try environment().parse(RenderFixtures.layout, name: "layouts/blog")
        #expect(try template.render(globals()) == RenderFixtures.expected)
    }

    @Test func theSameTemplateRendersConcurrently() async throws {
        let template = try environment().parse(RenderFixtures.layout, name: "layouts/blog")
        let globals = try globals()
        let outputs = await withTaskGroup(of: String?.self) { group in
            for _ in 0..<64 {
                group.addTask { try? template.render(globals) }
            }
            return await group.reduce(into: [String?]()) { $0.append($1) }
        }
        #expect(outputs.count == 64)
        #expect(outputs.allSatisfy { $0 == RenderFixtures.expected })
    }

    @Test func hostileStringsAreEscaped() throws {
        let hostile: LiquidValue = [
            "title": "<img src=x onerror=\"alert('1')\">", "articles": [],
        ]
        let template = try environment().parse(RenderFixtures.layout)
        let output = try template.render(["blog": hostile, "settings": ["per_page": 1]])
        #expect(!output.contains("<img"))
        #expect(output.contains("&lt;img src=x onerror=&quot;alert(&#39;1&#39;)&quot;&gt;"))
        #expect(output.contains("<p>No articles yet.</p>"))
        let shopify = Environment(syntax: .lax, outputEscaping: .none)
        #expect(try shopify.parse("{{ t }}").render(["t": "<b>"]) == "<b>")
        #expect(try Environment().parse("{{ t }}").render(["t": .safe("<b>")]) == "<b>")
    }

    @Test func customTagsAndFilters() throws {
        let template = try environment().parse("{{ 'Grace Brewster Hopper' | initials }}{% copyright %}")
        #expect(try template.render() == "GBH &copy;")
    }

    @Test func recursivePartialsRenderTreesAndStopAtTheDepthLimit() throws {
        let partials = [
            "comment":
                "{{ comment.body }}{% for reply in comment.replies %}({% render 'comment' with reply %}){% endfor %}",
            "forever": "{% render 'forever' %}",
        ]
        let template = try environment(partials: partials).parse("{% render 'comment' with thread %}", name: "page")
        let thread: LiquidValue = [
            "body": "a", "replies": [["body": "b", "replies": [["body": "c"]]], ["body": "d"]],
        ]
        #expect(try template.render(["thread": thread]) == "a(b(c))(d)")
        let endless = try environment(partials: partials).parse("{% render 'forever' %}", name: "page")
        let error = try #require(thrownLiquidError { try endless.render() })
        #expect(error.kind == .limitExceeded(.partialDepth))
        #expect(error.location?.templateName == "forever")
    }

    @Test func strictUndefinedVariables() throws {
        let environment = Environment(undefined: .strict)
        let template = try environment.parse("<h1>{{ page.title }}</h1>\n<p>{{ page.summary }}</p>", name: "page")
        let error = try #require(thrownLiquidError { try template.render(["page": ["title": "Home"]]) })
        #expect(error.kind == .undefinedVariable)
        #expect(error.location?.line == 2)
        #expect(error.description == "Liquid undefined variable error (page:2:4): undefined variable page.summary")
    }

    @Test func everyLimitIsBreachedByARealisticTemplate() throws {
        let catalog: LiquidValue = [
            "products": .array((1...200).map { ["title": .string("Product \($0)"), "variants": [1, 2, 3, 4, 5]] })
        ]
        let grid =
            "{% for product in collection.products %}{% for v in product.variants %}<i>{{ product.title }}</i>{% endfor %}{% endfor %}"
        let cases: [(LiquidLimits, String, LimitKind)] = [
            (LiquidLimits(maxLoopIterations: 500, maxRenderDuration: nil), grid, .loopIterations),
            (LiquidLimits(maxRenderScore: 1_000, maxRenderDuration: nil), grid, .renderScore),
            (LiquidLimits(maxOutputBytes: 4_096, maxRenderDuration: nil), grid, .outputBytes),
            (
                LiquidLimits(maxAssignBytes: 1_024, maxRenderDuration: nil), "{% capture all %}\(grid){% endcapture %}",
                .assignBytes
            ),
            (LiquidLimits(maxRenderDuration: .zero), grid, .deadline),
            (
                LiquidLimits(maxPartialDepth: 1, maxRenderDuration: nil), "{% render 'header' %}{% render 'nested' %}",
                .partialDepth
            ),
        ]
        for (limits, source, kind) in cases {
            let partials = RenderFixtures.partials.merging(["nested": "{% render 'header' %}"]) { $1 }
            let template = try environment(limits: limits, partials: partials).parse(source, name: "collection")
            let error = thrownLiquidError { try template.render(["collection": catalog]) }
            #expect(error?.kind == .limitExceeded(kind))
            #expect(error?.location != nil)
        }
        let unbounded = try environment().parse(grid)
        #expect(try unbounded.render(["collection": catalog]).count > 4_096)
    }

    @Test func aHostDeadlineAndMomentPerRender() throws {
        let stamp = Filter(name: "stamp") { _, _, context in .string("\(Int(context.now))@\(context.utcOffset)") }
        let template = try Environment(filters: [stamp]).parse("{{ '' | stamp }}")
        let options = RenderOptions(deadline: .now + .seconds(30), now: 1_767_225_600, utcOffset: -18_000)
        #expect(try template.render([:], options: options) == "1767225600@-18000")
    }
}

/// A host tag without markup.
private struct CopyrightTag: LiquidTag {
    static let name = "copyright"

    struct Node: LiquidNode {
        func render(into context: inout RenderContext) throws {
            try context.write(.safe(" &copy;"))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        try parser.expectEnd()
        return Node()
    }
}
