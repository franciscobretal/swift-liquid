import Liquid

/// `{% component name, key: value … %}`: a custom tag that renders a partial with its arguments, so that the fuzzers
/// check partials rendered through the extension API against the limits and the partial cache.
struct FuzzComponentTag: LiquidTag {
    static let name = "component"

    struct Node: LiquidNode {
        let name: LiquidExpression
        let arguments: [(name: String, value: LiquidExpression)]

        func render(into context: inout RenderContext) throws {
            guard case .string(let partial) = try context.evaluate(name) else {
                return
            }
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
        while parser.consume(","), let argument = try parser.parseKeywordArgument() {
            arguments.append(argument)
        }
        try parser.expectEnd()
        return Node(name: name, arguments: arguments)
    }
}
