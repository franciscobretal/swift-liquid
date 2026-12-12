import Liquid

/// `{% card 'name', key: value … %}`: renders the partial `cards/name` with its arguments, as `render` would render
/// it, and tells analysis so.
struct CardTag: LiquidTag {
    static let name = "card"

    struct Node: LiquidNode {
        let partial: String
        let arguments: [(name: String, value: LiquidExpression)]

        func render(into context: inout RenderContext) throws {
            var variables: [String: LiquidValue] = [:]
            for argument in arguments {
                variables[argument.name] = try context.evaluate(argument.value)
            }
            try context.renderPartial(named: partial, with: variables)
        }

        func analyze(into analysis: inout NodeAnalysis) {
            analysis.renderPartial(named: partial, arguments: arguments)
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        guard case .string(let name)? = try parser.parseExpression().literalValue else {
            throw parser.syntaxError("A card's name must be a quoted string")
        }
        var arguments: [(name: String, value: LiquidExpression)] = []
        while parser.consume(",") {
            guard let argument = try parser.parseKeywordArgument() else {
                throw parser.syntaxError("Expected an argument such as 'name: value'")
            }
            arguments.append(argument)
        }
        try parser.expectEnd()
        return Node(partial: "cards/" + name, arguments: arguments)
    }
}
