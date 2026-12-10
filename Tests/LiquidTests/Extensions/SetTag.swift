import Liquid

/// `{% set name = value | filters %}`: assigns as `assign` does.
struct SetTag: LiquidTag {
    static let name = "set"

    struct Node: LiquidNode {
        let name: String
        let value: LiquidExpression

        func render(into context: inout RenderContext) throws {
            try context.assign(try context.evaluate(value), to: name)
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        guard let name = parser.parseWord(), parser.consume("=") else {
            throw parser.syntaxError("Expected 'set name = value'")
        }
        return Node(name: name, value: try parser.parseFilteredExpressionToEnd())
    }
}
