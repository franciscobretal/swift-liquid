import Liquid
import LiquidTestSupport
import Testing

/// `{% literal how markup %}`: reads its markup as `how` says and writes what ``LiquidExpression/literalValue``
/// holds, or `none`.
private struct LiteralTag: LiquidTag {
    static let name = "literal"

    struct Node: LiquidNode {
        let value: LiquidValue?

        func render(into context: inout RenderContext) throws {
            try context.write(.string(value.map { "\($0)" } ?? "none"))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        let expression: LiquidExpression
        switch parser.parseWord() {
        case "filtered": expression = try parser.parseFilteredExpressionToEnd()
        case "condition": expression = try parser.parseConditionToEnd()
        default: expression = try parser.parseExpression()
        }
        return Node(value: expression.literalValue)
    }
}

/// What a tag can know of an expression when it parses.
@Suite("Liquid expressions")
struct LiquidExpressionTests {
    private func literal(_ markup: String) throws -> String {
        let environment = try Environment(syntax: .lax, outputEscaping: .none, tags: [LiteralTag.self])
        return try environment.parse("{% literal \(markup) %}").render()
    }

    @Test(arguments: [
        ("value 'card'", "\(LiquidValue.string("card"))"), ("value 3", "\(LiquidValue.int(3))"),
        ("value 2.5", "\(LiquidValue.double(2.5))"), ("value true", "\(LiquidValue.bool(true))"),
        ("value nil", "\(LiquidValue.null)"), ("filtered 'card'", "\(LiquidValue.string("card"))"),
    ])
    func literalsAreKnown(markup: String, expected: String) throws {
        #expect(try literal(markup) == expected)
    }

    @Test(arguments: [
        "value product.title", "value (1..3)", "value empty", "value blank", "filtered 'card' | upcase",
        "filtered product", "condition true", "condition 1 == 1",
    ])
    func everythingElseIsComputedWhenRendering(markup: String) throws {
        #expect(try literal(markup) == "none")
    }
}
