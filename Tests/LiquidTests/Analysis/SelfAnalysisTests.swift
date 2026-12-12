import Liquid
import Testing

/// Reads through `self` are reported under the variable they reach, as rendering reads them.
@Suite("Self analysis")
struct SelfAnalysisTests {
    private func globals(_ source: String, partials: [String: String] = [:]) throws -> [String] {
        try AnalysisTesting.globals(source, partials: partials)
    }

    private func locals(_ source: String, partials: [String: String] = [:]) throws -> [String] {
        try AnalysisTesting.locals(source, partials: partials)
    }

    @Test func aKeyKnownWhenParsingReadsTheVariableOfThatName() throws {
        #expect(try globals("{{ self.product.title }}{{ self['article'] }}") == ["product.title", "article"])
        #expect(try globals("{{ self.self['blog'].posts[0] }}") == ["self.blog.posts[0]"])
        #expect(try globals("{{ self.size }}{{ self.first.title }}") == ["size", "first.title"])
        #expect(
            try globals("{% if self.user.admin %}{% endif %}{% for p in self.products %}{% endfor %}") == [
                "user.admin", "products",
            ])
    }

    @Test func aComputedKeyReadsAComputedVariable() throws {
        #expect(try globals("{{ self[key].title }}") == ["[…].title", "key"])
        #expect(try globals("{{ self[self['name']] }}") == ["[…]", "name"])
        #expect(try globals("{% assign key = 'page' %}{{ self[key] }}") == ["[…]"])
    }

    @Test func selfReadWholeOrByIndexIsReadAsWritten() throws {
        #expect(try globals("{{ self }}{% assign s = self %}{{ self | map: 'title' }}") == ["self", "self", "self"])
        #expect(try globals("{{ self[0] }}{{ self.self[1] }}") == ["self[0]", "self[1]"])
        #expect(try globals("{% render 'card', context: self %}") == ["self"])
    }

    @Test func aKeyIsLocalWhereTheVariableIs() throws {
        let source =
            "{% assign title = 'x' %}{{ self.title }}{% for p in products %}{{ self.p.name }}{{ self.forloop.index }}{% endfor %}"
        #expect(try globals(source) == ["products"])
        #expect(try locals(source) == ["title", "p.name", "forloop.index"])
        #expect(try locals("{% increment views %}{{ self.views }}") == ["views"])
    }

    @Test func aSelfTheTemplateSetsHidesTheObject() throws {
        #expect(try locals("{% assign self = page %}{{ self.title }}{{ self[key] }}") == ["self.title", "self[…]"])
        #expect(try locals("{% increment self %}{{ self.title }}") == ["self.title"])
        #expect(try locals("{% for self in pages %}{{ self.title }}{% endfor %}") == ["self.title"])
        #expect(try globals("{% if x %}{% assign self = page %}{% endif %}{{ self.title }}") == ["x", "page", "title"])
    }

    @Test func aPartialReadsThroughItsOwnSelf() throws {
        let partials = [
            "card": "{{ self.product.title }}{{ self.caller }}{{ outer.title }}", "named": "{{ self.title }}",
        ]
        let source = "{% render 'card', product: item, outer: self %}{% render 'named', self: page %}"
        #expect(try globals(source, partials: partials) == ["item", "self", "caller", "page"])
        #expect(try locals(source, partials: partials) == ["product.title", "outer.title", "self.title"])
        let included = "{% assign caller = 1 %}{% include 'card', product: item, outer: 2 %}"
        #expect(try locals(included, partials: partials) == ["product.title", "caller", "outer.title"])
    }

    @Test func summariesKeepTheExpressionAsWritten() throws {
        let analysis = try AnalysisTesting.analyze("{% render 'card', product: self.product %}")
        let argument = try #require(analysis.partials.first?.arguments.first)
        #expect(argument.value.kind == .variable(VariableLookup([.key("self"), .key("product")])))
        #expect(analysis.globals.map(\.lookup.description) == ["product"])
    }
}
