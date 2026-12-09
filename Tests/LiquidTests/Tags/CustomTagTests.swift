import Liquid
import LiquidTestSupport
import Testing

private struct YearTag: LiquidTag {
    static let name = "year"

    struct Node: LiquidNode {
        let markup: String
    }

    static func parse(markup: String, location: TemplateLocation, environment: Environment) throws
        -> any LiquidNode
    {
        guard markup.isEmpty else {
            throw LiquidError(kind: .syntax, message: "year takes no markup", location: location)
        }
        return Node(markup: markup)
    }
}

@Suite("Custom tags")
struct CustomTagTests {
    private var environment: Environment {
        get throws { try Environment(tags: [YearTag.self]) }
    }

    @Test func customTagsBecomeCustomNodes() throws {
        let template = try environment.parse("© {% year %}")
        #expect(ASTDump.template(template) == #""© " custom(Node)"#)
    }

    @Test func customTagErrorsPropagate() {
        #expect(throws: LiquidError.self) { try environment.parse("{% year 2 %}") }
    }

    @Test func unregisteredTagsAreUnknown() {
        #expect(throws: LiquidError.self) { try environment.parse("{% month %}") }
    }

    @Test func customTagsAreNotBlank() throws {
        let template = try environment.parse("{% if a %} {% year %} {% endif %}")
        #expect(ASTDump.template(template) == #"if(a){" " custom(Node) " "}"#)
    }
}
