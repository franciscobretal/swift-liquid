import Liquid

/// `{% component 'name' %}`: the tag whose parsing the `LiquidExpression.literalValue` documentation shows. It
/// writes the partial's name.
struct ComponentNameTag: LiquidTag {
    static let name = "component"

    struct Node: LiquidNode {
        let partial: String

        func render(into context: inout RenderContext) throws {
            try context.write(.string(partial))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        // {% component 'product-card' %}
        let name = try parser.parseExpression()
        guard case .string(let partial)? = name.literalValue else {
            throw parser.syntaxError("The component's name must be a quoted string")
        }
        // partial == "product-card"
        try parser.expectEnd()
        return Node(partial: partial)
    }
}
