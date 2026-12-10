import Liquid

/// `{% byline user %}`: writes "by" and the user's name, escaped as the environment asks.
struct BylineTag: LiquidTag {
    static let name = "byline"

    struct Node: LiquidNode {
        let user: LiquidExpression

        func render(into context: inout RenderContext) throws {
            let user = try context.evaluate(user)
            try context.write(.safe("<span class=\"byline\">by "))
            try context.write(user)
            try context.write(.safe("</span>"))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        let user = try parser.parseExpression()
        try parser.expectEnd()
        return Node(user: user)
    }
}
