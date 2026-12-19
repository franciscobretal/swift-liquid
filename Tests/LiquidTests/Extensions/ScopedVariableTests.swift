import Liquid
import LiquidTestSupport
import Testing

/// `{% declared name %}`: writes the variable as the scopes hold it, or `absent` when only a global or nothing
/// does, then assigns what it found, `nil` for an absent one, so the rest of the template reads that.
private struct DeclaredTag: LiquidTag {
    static let name = "declared"

    struct Node: LiquidNode {
        let name: String

        func render(into context: inout RenderContext) throws {
            let value = try context.scopedVariable(named: name)
            try context.write(value ?? .string("absent"))
            try context.assign(value ?? .null, to: name)
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        guard let name = parser.parseWord() else {
            throw parser.syntaxError("Expected a variable name")
        }
        return Node(name: name)
    }
}

/// ``RenderContext/scopedVariable(named:)``: the scopes' variables, never a global.
@Suite("Scoped variables")
struct ScopedVariableTests {
    private func render(
        _ source: String, _ globals: [String: LiquidValue] = [:], partials: [String: String] = [:],
        limits: LiquidLimits = .untimed
    ) throws -> String {
        let environment = try Environment(
            limits: limits, tags: [DeclaredTag.self], partials: Rendering.Partials(partials))
        return try environment.parse(source, name: "test").render(globals)
    }

    @Test func aGlobalIsNotAScopedVariable() throws {
        #expect(try render("{% declared title %}", ["title": "Hat"]) == "absent")
    }

    @Test func anAssignedVariableIs() throws {
        #expect(try render("{% assign title = 'Cap' %}{% declared title %}", ["title": "Hat"]) == "Cap")
    }

    @Test func aLoopVariableIs() throws {
        #expect(try render("{% for title in list %}{% declared title %}{% endfor %}", ["list": ["a", "b"]]) == "ab")
    }

    @Test func aCounterIs() throws {
        #expect(try render("{% increment hits %}{% declared hits %}") == "01")
    }

    @Test func aRenderArgumentIsAndTheCallersVariablesAreNot() throws {
        let partials = ["card": "{% declared title %}/{% declared size %}"]
        let output = try render(
            "{% assign size = 3 %}{% render 'card', title: 'Cap' %}", ["title": "Hat", "size": 9], partials: partials)
        #expect(output == "Cap/absent")
    }

    @Test func assigningAnAbsentOneHidesTheGlobalForTheRestOfThePartial() throws {
        let partials = ["card": "{% declared title %}[{{ title }}]"]
        #expect(try render("{% render 'card' %}{{ title }}", ["title": "Hat"], partials: partials) == "absent[]Hat")
    }

    @Test func itIsScoredAsARead() throws {
        var limits = LiquidLimits.untimed
        limits.maxRenderScore = 1
        let error = thrownLiquidError { try render("{% declared title %}{% declared title %}", limits: limits) }
        #expect(error?.kind == .limitExceeded(.renderScore))
    }
}
