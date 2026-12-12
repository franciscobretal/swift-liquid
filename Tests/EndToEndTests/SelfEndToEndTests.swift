import Liquid
import LiquidTestSupport
import Testing

/// A page that picks its sections by name, read through `self`, from data decoded from JSON, through the public
/// API only.
@Suite("Self end to end")
struct SelfEndToEndTests {
    private static let page = """
        {%- assign featured = collection.products | where: 'featured' -%}
        {%- for name in page.sections -%}
          {%- assign section = self[name] -%}
          {%- if section %}{% render 'section', section: section, name: name, page_scope: self %}{% endif -%}
        {%- endfor -%}
        """

    private static let partials = [
        "section": """
        <section id="{{ name }}">{{ self.name | upcase }}: {{ section | size }} \
        {%- for product in section %} {{ product.title }}{% endfor %} \
        ({{ page_scope.page.title }}, {{ page_scope[name] | map: 'title' | join: '/' }})</section>
        """
    ]

    private static let data = """
        {"page": {"title": "Home", "sections": ["featured", "missing", "recent"]},
         "collection": {"products": [{"title": "Lamp", "featured": true}, {"title": "Desk"}]},
         "recent": [{"title": "Chair"}, {"title": "Desk"}]}
        """

    private func environment(limits: LiquidLimits = .default) -> Environment {
        Environment(limits: limits, partials: RenderFixtures.Partials(sources: Self.partials))
    }

    @Test func sectionsChosenByNameRenderWithTheirOwnScopeAndThePagesScope() throws {
        guard case .object(let data) = try LiquidValue(json: Self.data) else {
            Issue.record("expected an object")
            return
        }
        let globals = Dictionary(uniqueKeysWithValues: data.map { ($0.key, $0.value) })
        let output = try environment().parse(Self.page, name: "templates/page").render(globals)
        #expect(
            output == """
                <section id="featured">FEATURED: 1 Lamp (Home, Lamp)</section>\
                <section id="recent">RECENT: 2 Chair Desk (Home, Chair/Desk)</section>
                """)
    }

    @Test func analysisReportsTheVariablesSelfReads() throws {
        let template = try environment().parse(Self.page, name: "templates/page")
        let analysis = template.analyze(followingPartials: true)
        let globals = analysis.globals.map(\.lookup.description)
        #expect(globals == ["collection.products", "page.sections", "[…]", "self"])
        #expect(analysis.locals.map(\.lookup.description).contains("page_scope.page.title"))
    }

    @Test func readingSelfInALongLoopStopsAtTheScore() throws {
        let source =
            "{% for i in (1..1000000) %}{% for name in page.sections %}{% if self[name] %}{% endif %}{% endfor %}{% endfor %}"
        let globals: [String: LiquidValue] = ["page": ["sections": .array(Array(repeating: "page", count: 100))]]
        let limits = LiquidLimits(maxRenderScore: 100_000)
        let error = thrownLiquidError { try environment(limits: limits).parse(source).render(globals) }
        #expect(error?.kind == .limitExceeded(.renderScore))
    }
}
