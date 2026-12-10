import Liquid

struct RememberTag: LiquidTag {
    static let name = "remember"

    struct Node: LiquidNode {
        let variable: String
        let value: LiquidExpression

        func render(into context: inout RenderContext) throws {
            try context.assign(try context.evaluate(value), to: variable)
        }

        func analyze(into analysis: inout NodeAnalysis) {
            analysis.read(value)
            analysis.assign(variable)
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        guard let variable = parser.parseWord(), parser.consume("=") else {
            throw parser.syntaxError("Expected 'remember name = value'")
        }
        return Node(variable: variable, value: try parser.parseFilteredExpressionToEnd())
    }
}
