import Liquid
import LiquidTestSupport
import Testing

private final class ArticleDrop: LiquidDrop {
    func value(for key: String) -> LiquidValue? {
        key == "title" ? "Drops" : nil
    }

    var liquidSize: Int? { 7 }
    var liquidElements: [LiquidValue]? { ["x", "y"] }
}

private final class PlainDrop: LiquidDrop {
    let plain: LiquidValue

    init(_ plain: LiquidValue) {
        self.plain = plain
    }

    func value(for key: String) -> LiquidValue? { nil }
    func toLiquid() -> LiquidValue? { plain }
}

@Suite("Rendering variables")
struct VariableRenderingTests {
    private let globals: [String: LiquidValue] = [
        "article": ["title": "Hello", "tags": ["a", "b", "c"], "size": "custom", "author": ["name": "Ada"]],
        "list": [1, 2, 3], "word": "héllo", "key": "title", "index": 1, "range": .range(LiquidRange(2, 5)),
        "drop": .drop(AnyLiquidDrop(ArticleDrop())), "wide": .range(LiquidRange(Int.min, Int.max)),
    ]

    @Test(arguments: [
        ("{{ article.title }}", "Hello"), ("{{ article['title'] }}", "Hello"), ("{{ article[key] }}", "Hello"),
        ("{{ article.author.name }}", "Ada"), ("{{ article.tags[0] }}", "a"), ("{{ article.tags[-1] }}", "c"),
        ("{{ article.tags[-4] }}", ""), ("{{ article.tags[3] }}", ""), ("{{ article.tags[index] }}", "b"),
        ("{{ article.tags.size }}", "3"), ("{{ article.tags.first }}", "a"), ("{{ article.tags.last }}", "c"),
        ("{{ article.size }}", "custom"), ("{{ article.author.size }}", "1"), ("{{ article.author.first }}", "nameAda"),
        ("{{ article.author.last }}", ""), ("{{ word.size }}", "5"), ("{{ word.first }}", "h"),
        ("{{ word.last }}", "o"), ("{{ word.other }}", ""), ("{{ range.size }}", "4"), ("{{ range.first }}", "2"),
        ("{{ range.last }}", "5"), ("{{ range.other }}", ""), ("{{ list.0 }}", ""), ("{{ list['first'] }}", ""),
        ("{{ article['size'] }}", "custom"), ("{{ word['size'] }}", ""),
        ("{{ drop.title }}", "Drops"), ("{{ drop.size }}", "7"), ("{{ drop.first }}", "x"), ("{{ drop.last }}", "y"),
        ("{{ drop.missing }}", ""), ("{{ drop[0] }}", ""), ("{{ ['article'].title }}", "Hello"), ("{{ [0] }}", ""),
        ("{{ [index] }}", ""), ("{{ article.title.missing.deeper }}", ""), ("{{ list.size.size }}", "8"),
        ("{{ wide.size }}", ""), ("{{ article.tags[1.0] }}", ""), ("{{ article[0] }}", ""), ("{{ drop }}", ""),
        ("{{ index.size }}", "8"), ("{{ index[size] }}", ""), ("{{ index.first }}", ""), ("{{ index.last }}", ""),
        ("{{ index.other }}", ""), ("{% assign f = 1.5 %}{{ f.size }}", ""), ("{{ index.size | plus: 1 }}", "9"),
    ])
    func lookups(source: String, expected: String) throws {
        #expect(try Rendering.render(source, globals) == expected)
    }

    @Test func dropsStandForTheirPlainValue() throws {
        let drop = LiquidValue.drop(AnyLiquidDrop(PlainDrop(["k": "v"])))
        #expect(try Rendering.render("{{ d.k }}", ["d": drop]) == "v")
        #expect(try Rendering.render("{{ d }}", ["d": .drop(AnyLiquidDrop(PlainDrop(["a", "b"])))]) == "ab")
        #expect(try Rendering.render("{{ d }}", ["d": .drop(AnyLiquidDrop(PlainDrop(.safe("<b>"))))]) == "<b>")
        let selfReferencing = LiquidValue.drop(AnyLiquidDrop(PlainDrop(drop)))
        #expect(try Rendering.render("{{ d }}", ["d": selfReferencing]) == "")
    }

    @Test func strictUndefinedThrowsWithTheLocation() throws {
        let environment = Rendering.environment(undefined: .strict)
        let error = try #require(Rendering.error("ok\n  {{ article.missing }}", globals, in: environment))
        #expect(error.kind == .undefinedVariable)
        #expect(error.message == "undefined variable article.missing")
        #expect(error.location?.line == 2)
        #expect(error.location?.column == 3)
        #expect(error.location?.templateName == "test")
        #expect(Rendering.error("{{ nothing }}", in: environment)?.message == "undefined variable nothing")
        #expect(
            Rendering.error("{{ list[index][0] }}", globals, in: environment)?.message
                == "undefined variable list[…][0]")
        #expect(
            Rendering.error("{{ article[key].x }}", globals, in: environment)?.message
                == "undefined variable article[…].x")
        for source in ["{% if gone %}{% endif %}", "{% for i in gone %}{% endfor %}", "{{ 1 | f: gone }}"] {
            let strict = Rendering.environment(undefined: .strict, filters: [Filter(name: "f") { input, _ in input }])
            #expect(Rendering.error(source, in: strict)?.kind == .undefinedVariable, "\(source)")
        }
    }

    @Test func strictUndefinedAcceptsNilValuesThatExist() throws {
        let environment = Rendering.environment(undefined: .strict)
        #expect(try Rendering.render("{{ n }}{% assign a = nil %}{{ a }}", ["n": .null], in: environment) == "")
    }

    @Test func lookupOrderIsScopesThenCountersThenGlobals() throws {
        #expect(try Rendering.render("{% increment n %}{{ n }}", ["n": 5]) == "56")
        #expect(try Rendering.render("{% assign n = 'a' %}{% increment n %}{{ n }}") == "0a")
        #expect(try Rendering.render("{% for n in (7..7) %}{{ n }}{% endfor %}{{ n }}", ["n": 1]) == "71")
    }
}
