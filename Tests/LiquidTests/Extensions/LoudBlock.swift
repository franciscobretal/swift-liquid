import Liquid

/// `{% loud_block %}…{% endloud_block %}`: captures its body and writes it in capitals.
struct LoudBlock: LiquidBlock {
    static let name = "loud_block"

    struct Node: LiquidNode {
        let body: LiquidBody

        func render(into context: inout RenderContext) throws {
            switch try context.capture(body) {
            case .safe(let html): try context.write(.safe(html.uppercased()))
            case let other: try context.write(.string(other.text.uppercased()))
            }
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        try parser.expectEnd()
        return Node(body: parser.body)
    }
}
