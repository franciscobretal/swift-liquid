import Liquid
import LiquidTestSupport
import Testing

private struct YearTag: LiquidTag {
    static let name = "year"

    struct Node: LiquidNode {
        func render(into context: inout RenderContext) throws {
            try context.write(2026)
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        guard parser.isAtEnd else {
            throw parser.syntaxError("year takes no markup")
        }
        return Node()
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
