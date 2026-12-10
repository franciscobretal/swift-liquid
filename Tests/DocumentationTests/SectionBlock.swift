import Liquid

/// The block whose rendering the `RenderContext` documentation shows: `{% section title %}…{% endsection %}`.
struct SectionBlock: LiquidBlock {
    static let name = "section"

    struct Node: LiquidNode {
        let title: LiquidExpression
        let body: LiquidBody

        func render(into context: inout RenderContext) throws {
            let heading = try context.evaluate(title)
            try context.write(.safe("<h2>"))
            try context.write(heading)
            try context.write(.safe("</h2>"))
            try context.render(body, with: ["heading": heading])
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        Node(title: try parser.parseFilteredExpressionToEnd(), body: parser.body)
    }
}
