import Foundation
import Liquid
import LiquidTestSupport
import Testing

private struct ThrowingSource: PartialSource {
    struct Unreachable: Error, CustomStringConvertible {
        var description: String { "the store is unreachable" }
    }

    func partial(named name: String) throws -> PartialContent? {
        switch name {
        case "liquid": throw LiquidError(kind: .argument, message: "bad name", location: nil)
        case "parsed": return .template(try Environment().parse("[{{ v }}]", name: "parsed"))
        default: throw Unreachable()
        }
    }
}

@Suite("Rendering partials")
struct PartialRenderingTests {
    private let partials = [
        "product": "{{ product.title }}-{{ forloop.index0 }}-{{ x }}.",
        "card": "<{{ card }}|{{ title }}|{{ outer }}>",
        "assigner": "{% assign inner = 'set' %}{% increment c %}",
        "breaker": "a{% break %}b",
        "lists/item": "({{ item }})",
        "includer": "{% include 'card' %}",
        "loop": "{% for i in (1..2) %}{{ forloop.parentloop.index }}{% endfor %}",
        "self": "{% render 'self' %}",
        "ping": "{% include 'pong' %}",
        "pong": "{% include 'ping' %}",
        "broken": "{% if %}",
        "counter": "{% increment c %}",
        "menu":
            "{% for item in items %}<li>{{ item.title }}{% if item.items %}<ul>{% render 'menu', items: item.items %}</ul>{% endif %}</li>{% endfor %}",
        "registers":
            "{% cycle 'a', 'b' %}{% ifchanged %}X{% endifchanged %}{% for i in (1..4) limit: 2 offset: continue %}{{ i }}{% endfor %}",
    ]

    private var environment: Environment {
        Rendering.environment(partials: partials)
    }

    @Test(arguments: [
        ("{% render 'card' %}", "<||O>"),
        ("{% render 'card', title: 'T' %}", "<|T|O>"),
        ("{% render 'card' with 'C', title: outer %}", "<C|O|O>"),
        ("{% render 'card' with nil %}", "<||O>"),
        ("{% render 'card' with 'C' as title %}", "<|C|O>"),
        ("{% render 'card' with 'C', card: 'k' %}", "<C||O>"),
        ("{% render 'product' for products %}", "a-0-.b-1-."),
        ("{% render 'product' for products as p, x: 1 %}", "-0-1.-1-1."),
        ("{% render 'product' for 'str' as product %}", "--."),
        ("{% render 'lists/item' for (1..3) %}", "(1)(2)(3)"),
        ("{% render 'lists/item' with list %}", "(12)"),
        ("{% render 'assigner' %}{{ inner }}{% increment c %}", "00"),
        ("{% render 'breaker' %}c", "ac"),
        ("{% for i in (1..2) %}{% render 'loop' %}{% endfor %}", ""),
        ("{% render 'loop' %}", ""),
    ])
    func render(source: String, expected: String) throws {
        let globals: [String: LiquidValue] = [
            "outer": "O", "products": [["title": "a"], ["title": "b"]], "list": [1, 2],
        ]
        #expect(try Rendering.render(source, globals, in: environment) == expected)
    }

    @Test(arguments: [
        ("{% include 'card' %}", "<||O>"),
        ("{% include 'card' with 'C' %}", "<C||O>"),
        ("{% include 'card' for 'C' %}", "<C||O>"),
        ("{% include 'card' with list %}", "<1||O><2||O>"),
        ("{% include 'card', title: 'T' %}{{ title }}", "<|T|O>"),
        ("{% include 'card' with 'C' as title %}", "<|C|O>"),
        ("{% include 'assigner' %}{{ inner }}{% increment c %}", "0set1"),
        ("{% for i in (1..3) %}{{ i }}{% include 'breaker' %}{% endfor %}", "1a"),
        ("{% include name %}", "<||O>"),
        ("{% include 'lists/item' %}", "()"),
        ("{% assign card = 'own' %}{% include 'card' %}", "<own||O>"),
        ("{% for i in (1..2) %}{% include 'loop' %}{% endfor %}", "1122"),
        ("{% include 'card' with empty_list %}", ""),
    ])
    func include(source: String, expected: String) throws {
        let globals: [String: LiquidValue] = ["outer": "O", "list": [1, 2], "name": "card", "empty_list": []]
        #expect(try Rendering.render(source, globals, in: environment) == expected)
    }

    @Test func aRenderBindingIsSetEvenWhenNil() throws {
        let environment = Rendering.environment(partials: ["card": "[{{ card }}][{{ item }}][{{ forloop }}]"])
        let globals: [String: LiquidValue] = ["card": "global", "item": "global", "forloop": "global"]
        #expect(
            try Rendering.render("{% render 'card' with missing %}", globals, in: environment) == "[][global][global]")
        #expect(
            try Rendering.render("{% render 'card' with missing as item %}", globals, in: environment)
                == "[global][][global]")
        #expect(try Rendering.render("{% render 'card' for missing %}", globals, in: environment) == "[][global][]")
        #expect(try Rendering.render("{% render 'card' for 5 %}", globals, in: environment) == "[5][global][]")
        #expect(try Rendering.render("{% render 'card' %}", globals, in: environment) == "[global][global][global]")
        // A nil value leaves an argument of the alias's name in place, as Shopify sets arguments first.
        #expect(
            try Rendering.render("{% render 'card' for missing as item, item: 0 %}", globals, in: environment)
                == "[global][0][]")
    }

    @Test func includeIsNotAllowedInsideRenderOrWhenDisabled() throws {
        let inRender = try #require(Rendering.error("{% render 'includer' %}", in: environment))
        #expect(inRender.kind == .render)
        #expect(inRender.message == "include usage is not allowed in this context")
        #expect(inRender.location?.templateName == "includer")
        let disabled = Rendering.environment(partials: partials, allowsInclude: false)
        #expect(
            Rendering.error("{% include 'card' %}", in: disabled)?.message
                == "include usage is not allowed in this context")
        #expect(try Rendering.render("{% render 'card' %}", in: disabled) == "<||>")
    }

    @Test func dynamicIncludeNamesMustBeStrings() {
        let error = Rendering.error("{% include name %}", ["name": 1], in: environment)
        #expect(error?.kind == .argument)
        #expect(error?.message == "Argument error in tag 'include' - Illegal template name")
    }

    @Test func partialsMayRenderThemselves() throws {
        let items: LiquidValue = [
            ["title": "a", "items": [["title": "b", "items": [["title": "c"]]]]], ["title": "d"],
        ]
        #expect(
            try Rendering.render("{% render 'menu', items: items %}", ["items": items], in: environment)
                == "<li>a<ul><li>b<ul><li>c</li></ul></li></ul></li><li>d</li>")
    }

    @Test func unboundedRecursionStopsAtThePartialDepth() throws {
        let error = try #require(Rendering.error("{% render 'self' %}", in: environment))
        #expect(error.kind == .limitExceeded(.partialDepth))
        #expect(error.message == "Partials nest more than the limit of 32 levels")
        #expect(error.location?.templateName == "self")
        let mutual = Rendering.error("{% include 'ping' %}", in: environment)
        #expect(mutual?.kind == .limitExceeded(.partialDepth))
        let shallow = Rendering.environment(
            limits: LiquidLimits(maxPartialDepth: 3, maxRenderDuration: nil), partials: partials)
        #expect(
            Rendering.error("{% render 'self' %}", in: shallow)?.message
                == "Partials nest more than the limit of 3 levels")
    }

    @Test func renderStartsWithFreshRegistersAndKeepsItsChangesInside() throws {
        let source = """
            {% cycle 'a', 'b' %}{% render 'registers' %}{% cycle 'a', 'b' %}|\
            {% ifchanged %}X{% endifchanged %}{% render 'registers' %}|\
            {% for i in (1..4) limit: 2 %}{{ i }}{% endfor %}{% render 'registers' %}\
            {% for i in (1..4) offset: continue %}{{ i }}{% endfor %}
            """
        #expect(try Rendering.render(source, in: environment) == "aaX12b|XaX12|12aX1234")
        let included = "{% cycle 'a', 'b' %}{% include 'registers' %}{% cycle 'a', 'b' %}"
        #expect(try Rendering.render(included, in: environment) == "abX12a")
    }

    @Test func eachPartialIsLoadedOncePerRender() throws {
        let source = CountingSource(partials: ["item": "{{ item }}"])
        let environment = Environment(syntax: .lax, partials: source)
        let template = try environment.parse(
            "{% for i in (1..5) %}{% render 'item', item: i %}{% include 'item' %}{% endfor %}")
        #expect(try template.render() == "12345")
        #expect(source.requests() == 1)
        _ = try template.render()
        #expect(source.requests() == 2)
    }

    @Test func partialsParseWithinTheRendersLimits() throws {
        let environment = Rendering.environment(partials: ["big": String(repeating: "x", count: 100)])
        let options = RenderOptions(limits: LiquidLimits(maxSourceBytes: 50, maxRenderDuration: nil))
        let error = Rendering.error("{% render 'big' %}", in: environment, options: options)
        #expect(error?.kind == .limitExceeded(.sourceBytes))
        #expect(try Rendering.render("{% render 'big' %}", in: environment).count == 100)
    }

    @Test func theDepthIsCheckedBeforeThePartialIsLoaded() {
        let source = CountingSource(partials: ["item": "x"])
        let environment = Environment(
            limits: LiquidLimits(maxPartialDepth: 0, maxRenderDuration: nil), syntax: .lax, partials: source)
        let error = thrownLiquidError { try environment.parse("{% render 'item' %}").render() }
        #expect(error?.kind == .limitExceeded(.partialDepth))
        #expect(source.requests() == 0)
    }

    @Test func missingPartialsAndSources() throws {
        let missing = try #require(Rendering.error("x\n {% render 'nope' %}", in: environment))
        #expect(missing.kind == .render)
        #expect(missing.message == "Could not find partial 'nope'")
        #expect(missing.location?.line == 2)
        #expect(missing.location?.column == 2)
        let noSource = Environment(syntax: .lax)
        #expect(
            Rendering.error("{% render 'a' %}", in: noSource)?.message
                == "Could not find partial 'a': the environment has no partial source")
    }

    @Test func partialSyntaxErrorsPointIntoThePartial() throws {
        let error = try #require(
            Rendering.error("{% render 'broken' %}", in: Rendering.environment(.strict, partials: partials)))
        #expect(error.kind == .syntax)
        #expect(error.location?.templateName == "broken")
    }

    @Test func sourceErrorsAreLocatedAtTheTag() throws {
        let environment = Environment(syntax: .lax, partials: ThrowingSource())
        let foreign = try #require(Rendering.error("ab {% render 'x' %}", in: environment))
        #expect(foreign.kind == .render)
        #expect(foreign.message == "the store is unreachable")
        #expect(foreign.location?.column == 4)
        let liquid = try #require(Rendering.error("{% render 'liquid' %}", in: environment))
        #expect(liquid.kind == .argument)
        #expect(liquid.location?.column == 1)
        #expect(try Rendering.render("{% render 'parsed', v: 1 %}", in: environment) == "[1]")
    }

    @Test func errorsInsidePartialsCarryThePartialsLocation() throws {
        let fail = Filter(name: "fail") { _, _ in throw LiquidError(kind: .argument, message: "no", location: nil) }
        let environment = Rendering.environment(filters: [fail], partials: ["deep": "line\n  {{ 1 | fail }}"])
        let error = try #require(Rendering.error("{% render 'deep' %}", in: environment))
        #expect(error.location?.templateName == "deep")
        #expect(error.location?.line == 2)
        #expect(error.location?.column == 10)
    }

    @Test func renderForCountsIterations() {
        let limits = LiquidLimits(maxLoopIterations: 2, maxRenderDuration: nil)
        let environment = Rendering.environment(limits: limits, partials: partials)
        let error = Rendering.error("{% render 'lists/item' for (1..3) %}", in: environment)
        #expect(error?.kind == .limitExceeded(.loopIterations))
        let including = Rendering.error("{% include 'lists/item' with list %}", ["list": [1, 2, 3]], in: environment)
        #expect(including?.kind == .limitExceeded(.loopIterations))
    }
}

/// A partial source that counts how often it is asked.
private final class CountingSource: PartialSource, @unchecked Sendable {
    private let partials: [String: String]
    private let lock = NSLock()
    private var count = 0

    init(partials: [String: String]) {
        self.partials = partials
    }

    func partial(named name: String) throws -> PartialContent? {
        lock.withLock { count += 1 }
        return partials[name].map(PartialContent.source)
    }

    func requests() -> Int {
        lock.withLock { count }
    }
}
