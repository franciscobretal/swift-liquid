import Liquid

/// `{% loud value | filters %}`: writes the value in capitals.
struct LoudTag: LiquidTag {
    static let name = "loud"

    struct Node: LiquidNode {
        let value: LiquidExpression

        func render(into context: inout RenderContext) throws {
            let value = try context.evaluate(value)
            try context.write(.string(value.text.uppercased()))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        Node(value: try parser.parseFilteredExpressionToEnd())
    }
}

extension LiquidValue {
    /// The value as `{{ }}` writes it, for the test tags.
    var text: String {
        switch self {
        case .string(let text), .safe(let text): text
        case .int(let number): String(number)
        case .bool(let flag): String(flag)
        case .null: ""
        default: "\(self)"
        }
    }
}
