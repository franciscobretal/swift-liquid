import Liquid

/// `{% component name, key: value … %}`: renders the partial `name` with its keyword arguments, as `render` does. A
/// quoted name is known to analysis; any other expression is evaluated when rendering.
struct ComponentTag: LiquidTag {
    static let name = "component"

    struct Node: LiquidNode {
        let name: LiquidExpression
        let arguments: [(name: String, value: LiquidExpression)]

        func render(into context: inout RenderContext) throws {
            let partial = try context.evaluate(name).text
            var variables: [String: LiquidValue] = [:]
            for argument in arguments {
                variables[argument.name] = try context.evaluate(argument.value)
            }
            try context.renderPartial(named: partial, with: variables)
        }

        func analyze(into analysis: inout NodeAnalysis) {
            guard case .string(let partial)? = name.literalValue else {
                analysis.read(name)
                return analysis.renderPartial(named: nil, arguments: arguments)
            }
            analysis.renderPartial(named: partial, arguments: arguments)
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        let name = try parser.parseExpression()
        var arguments: [(name: String, value: LiquidExpression)] = []
        while parser.consume(",") || !parser.isAtEnd {
            guard let argument = try parser.parseKeywordArgument() else {
                throw parser.syntaxError("Expected an argument such as 'name: value'")
            }
            arguments.append(argument)
        }
        return Node(name: name, arguments: arguments)
    }
}
