import Liquid

/// `{% loud_block %}…{% endloud_block %}`: a custom block that captures its body and writes it in capitals, keeping
/// it safe when it was, so that the fuzzers check custom output against escaping and the output limit.
struct FuzzLoudBlock: LiquidBlock {
    static let name = "loud_block"

    struct Node: LiquidNode {
        let body: LiquidBody

        func render(into context: inout RenderContext) throws {
            switch try context.capture(body) {
            case .safe(let html): try context.write(.safe(html.uppercased()))
            case .string(let text): try context.write(.string(text.uppercased()))
            case let other: try context.write(other)
            }
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        try parser.expectEnd()
        return Node(body: parser.body)
    }
}
