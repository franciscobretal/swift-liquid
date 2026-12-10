import Liquid

/// `{% keep value %}…{% endkeep %}`: hands its parts to the ``PartsStash`` when it is parsed.
struct KeepBlock: LiquidBlock {
    static let name = "keep"

    struct Node: LiquidNode {
        func render(into context: inout RenderContext) throws {}
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        PartsStash.current?.parts = (try parser.parseExpression(), parser.body)
        return Node()
    }
}
