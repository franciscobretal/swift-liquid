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

    @Test func cyclesFailAtOnce() throws {
        let error = try #require(Rendering.error("{% render 'self' %}", in: environment))
        #expect(error.kind == .limitExceeded(.partialDepth))
        #expect(error.message == "The partial 'self' renders itself")
        #expect(error.location?.templateName == "self")
        #expect(
            Rendering.error("{% include 'ping' %}", in: environment)?.message == "The partial 'ping' renders itself")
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
        let limits = LiquidLimits(maxLoopIterations: 2)
        let environment = Rendering.environment(limits: limits, partials: partials)
        let error = Rendering.error("{% render 'lists/item' for (1..3) %}", in: environment)
        #expect(error?.kind == .limitExceeded(.loopIterations))
        let including = Rendering.error("{% include 'lists/item' with list %}", ["list": [1, 2, 3]], in: environment)
        #expect(including?.kind == .limitExceeded(.loopIterations))
    }
}
