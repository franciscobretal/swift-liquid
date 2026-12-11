import Liquid

/// `{% layout 'name' %}…{% endlayout %}`: captures its body and renders the partial `name` with it as `content`, as
/// a layout or a component with a slot does.
struct LayoutBlock: LiquidBlock {
    static let name = "layout"

    struct Node: LiquidNode {
        let partial: String
        let body: LiquidBody

        func render(into context: inout RenderContext) throws {
            let content = try context.capture(body)
            try context.renderPartial(named: partial, with: ["content": content])
        }

        func analyze(into analysis: inout NodeAnalysis) {
            analysis.analyze(body)
            analysis.renderPartial(named: partial, variables: ["content"])
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        let name = try parser.parseExpression()
        guard case .string(let partial)? = name.literalValue else {
            throw parser.syntaxError("The layout's name must be a quoted string")
        }
        try parser.expectEnd()
        return Node(partial: partial, body: parser.body)
    }
}
