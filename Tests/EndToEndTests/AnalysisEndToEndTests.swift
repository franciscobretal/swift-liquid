import Foundation
import Liquid
import LiquidTestSupport
import Testing

/// Analysis of whole templates through the public API only: what a host checks before it accepts a template.
@Suite("Analysis end to end")
struct AnalysisEndToEndTests {
    private func layoutEnvironment(_ partials: [String: String] = RenderFixtures.partials) -> Environment {
        Environment(filters: [RenderFixtures.initials], partials: RenderFixtures.Partials(sources: partials))
    }

    @Test func aLayoutWithPartialsListsTheGlobalsItAndItsPartialsRead() throws {
        let template = try layoutEnvironment().parse(RenderFixtures.layout, name: "layout")
        let analysis = template.analyze(followingPartials: true)
        #expect(analysis.problems.isEmpty)
        #expect(Set(analysis.globals.compactMap(\.lookup.root)) == ["blog", "settings"])
        #expect(
            Set(analysis.globals.map(\.lookup.description)).isSuperset(of: [
                "blog.title", "settings.search", "blog.articles", "settings.per_page",
            ]))
        #expect(
            Set(analysis.locals.compactMap(\.lookup.root)) == [
                "article", "tag", "forloop", "title", "show_search", "src", "image", "site",
            ])
        #expect(Set(analysis.locals.map(\.location.templateName)) == ["layout", "header", "video", "image", "footer"])
        #expect(analysis.filters.map(\.name) == ["initials"])
        #expect(Set(analysis.tags.map(\.name)) == ["render", "for", "cycle", "if", "case", "unless"])
    }

    @Test func partialArgumentsCanBeCheckedAgainstWhatEachPartialExpects() throws {
        let analysis = try layoutEnvironment().parse(RenderFixtures.layout, name: "layout").analyze()
        let expected: [String: Set<String>] = ["header": ["title", "show_search"], "video": ["src"]]
        for partial in analysis.partials {
            let name = try #require(partial.name)
            #expect(Set(partial.arguments.map(\.name)) == expected[name] ?? [], "\(name)")
        }
        let image = try #require(analysis.partials.first { $0.name == "image" })
        #expect(image.alias == "image")
        guard case .for(let images)? = image.binding else {
            Issue.record("the image partial is rendered for each image")
            return
        }
        #expect(images.variables.map(\.description) == ["article.images"])
        #expect(analysis.problems.isEmpty)
    }

    @Test func aPartialThatReadsAnUndeclaredVariableIsFound() throws {
        var partials = RenderFixtures.partials
        partials["footer"] = "<footer>{{ site.title }} {{ secret_token }}</footer>"
        let analysis = try layoutEnvironment(partials).parse(RenderFixtures.layout, name: "layout")
            .analyze(followingPartials: true)
        let unexpected = analysis.globals.filter { !["blog", "settings"].contains($0.lookup.root ?? "") }
        #expect(unexpected.map { "\($0.location): \($0.lookup)" } == ["footer:1:26: secret_token"])
    }

    @Test func includeSharesTheCallersScope() throws {
        let partials = ["pagination": "{{ pager.current }} of {{ section.pages.size }}{% assign paginated = true %}"]
        let source = Fixtures.docsIndex + "{% if paginated %}{{ shown }}{% endif %}"
        let environment = Environment(partials: Rendering.Partials(partials))
        let analysis = try environment.parse(source, name: "docs").analyze(followingPartials: true)
        #expect(
            analysis.globals.compactMap(\.lookup.root).allSatisfy {
                ["section", "shown", "remaining", "paginated"].contains($0)
            })
        #expect(analysis.locals.map(\.lookup.description).contains("pager.current"))
        // The include may render nothing, for an empty array, so what it assigns is not certainly set after it.
        #expect(analysis.globals.map(\.lookup.description).contains("paginated"))
        #expect(analysis.globals.map(\.lookup.description).contains("section.pages.size"))
        #expect(analysis.partials.map(\.kind) == [.include])
    }

    @Test func aPartialCycleIsFollowedOnce() throws {
        let partials = [
            "comment":
                "<li>{{ comment.body }}{% if comment.replies %}{% render 'thread', comments: comment.replies %}{% endif %}</li>",
            "thread": "<ul>{% for reply in comments %}{% render 'comment', comment: reply %}{% endfor %}</ul>",
        ]
        let environment = Environment(partials: Rendering.Partials(partials))
        let analysis = try environment.parse("{% render 'thread', comments: article.comments %}")
            .analyze(followingPartials: true)
        #expect(analysis.problems.isEmpty)
        #expect(analysis.globals.map(\.lookup.description) == ["article.comments"])
        #expect(analysis.partials.map(\.name) == ["thread", "comment", "thread"])
    }

    @Test func customTagsAndBlocksAreAnalysedWithoutAndWithHostCode() throws {
        let environment = try Environment(
            tags: [ChunkBlock.self, BylineTag.self, SiteTag.self],
            partials: Rendering.Partials(["footer": "{% site %}"]))
        let source = """
            {% chunk collection.products by size %}{% for product in chunk %}{{ product.title }}{% endfor %}\
            {% else %}{{ empty_message }}{% endchunk %}{% byline user %}{% render 'footer' %}
            """
        let analysis = try environment.parse(source).analyze(followingPartials: true)
        #expect(analysis.globals.map(\.lookup.description) == ["collection.products", "size", "empty_message", "user"])
        #expect(analysis.locals.map(\.lookup.description) == ["chunk", "product.title"])
        #expect(analysis.tags.map(\.name) == ["chunk", "for", "byline", "render", "site"])
    }

    @Test func aDynamicPartialNameIsReported() throws {
        let environment = Environment(partials: Rendering.Partials(["card": "{{ x }}"]))
        let analysis = try environment.parse("{% include product.template_suffix %}{% include 'card' %}")
            .analyze(followingPartials: true)
        #expect(analysis.partials.map(\.name) == [nil, "card"])
        #expect(analysis.problems.map(\.kind) == [.dynamicPartialName])
        #expect(analysis.globals.map(\.lookup.description) == ["product.template_suffix", "card", "x"])
    }

    @Test func analysisLeavesRenderingUnchanged() async throws {
        let template = try layoutEnvironment().parse(RenderFixtures.layout, name: "layout")
        let globals = try JSONDecoder().decode([String: LiquidValue].self, from: Data(RenderFixtures.json.utf8))
        let before = try template.render(globals)
        let analyses = await withTaskGroup(of: TemplateAnalysis.self) { group in
            for _ in 0..<8 {
                group.addTask { template.analyze(followingPartials: true) }
            }
            return await group.reduce(into: []) { $0.append($1) }
        }
        #expect(Set(analyses).count == 1)
        #expect(try template.render(globals) == before)
        #expect(before == RenderFixtures.expected)
    }

    @Test func aHostileTemplateGetsABoundedAnalysis() throws {
        // Each partial includes the next ten times: followed naively, 10^30 partials.
        let partials = Dictionary(
            uniqueKeysWithValues: (0..<30).map { level in
                (
                    "p\(level)",
                    "{{ v\(level) }}"
                        + String(repeating: "{% assign a = a | append: 1 %}{% include 'p\(level + 1)' %}", count: 10)
                )
            })
        let environment = Environment(
            limits: LiquidLimits(maxRenderScore: 100_000, maxRenderDuration: nil),
            partials: Rendering.Partials(partials))
        let clock = ContinuousClock()
        let start = clock.now
        let analysis = try environment.parse("{% include 'p0' %}").analyze(followingPartials: true)
        #expect(clock.now - start < .seconds(10))
        #expect(analysis.problems.contains { $0.kind == .limitExceeded(.renderScore) })
        #expect(analysis.globals.map(\.lookup.description).contains("v5"))
        #expect(analysis.partials.count <= 30 * 10 + 1)
    }

    /// A template of 30,000 partial tags took 7 to 10 s to analyse, past the 5 s default: past the deadline, only
    /// following partials stopped.
    @Test func analysisOfAHugeTemplateStopsAtTheDeadlineAndSaysWhere() throws {
        let card = "{{ product.title }}{% if product.available %}{{ product.price }}{% endif %}"
        let partials = ["card": String(repeating: card, count: 100)]
        let source = String(repeating: "{% include 'card' %}", count: 10_000) + "{{ footer }}"
        let environment = Environment(
            limits: LiquidLimits(maxRenderScore: .max, maxRenderDuration: .milliseconds(50)),
            partials: Rendering.Partials(partials))
        let template = try environment.parse(source)
        let clock = ContinuousClock()
        let start = clock.now
        let analysis = template.analyze(followingPartials: true)
        #expect(clock.now - start < .milliseconds(50) + .seconds(LimitTiming.budget))
        let stop = try #require(analysis.problems.last)
        #expect(stop.kind == .limitExceeded(.deadline))
        #expect(stop.partialName == nil)
        #expect(!analysis.globals.contains { $0.lookup.description == "footer" })
        // A host that accepts only fully analysed templates rejects this one.
        #expect(!analysis.problems.isEmpty)
    }
}
