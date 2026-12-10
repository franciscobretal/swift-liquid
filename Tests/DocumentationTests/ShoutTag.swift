import Liquid

struct ShoutTag: LiquidTag {
    static let name = "shout"

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        ShoutNode(value: try parser.parseFilteredExpressionToEnd())
    }
}
