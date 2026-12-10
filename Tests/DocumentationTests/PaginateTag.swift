import Liquid

/// The tag whose parsing the `TagParser` documentation and the Extending article show.
struct PaginateTag: LiquidTag {
    static let name = "paginate"

    struct Node: LiquidNode {
        let items: LiquidExpression
        let pageSize: LiquidExpression

        func render(into context: inout RenderContext) throws {
            let items = try context.evaluate(items)
            let pageSize = try context.evaluate(pageSize)
            guard case .array(let elements) = items, case .int(let size) = pageSize, size > 0 else {
                return
            }
            try context.write(.int((elements.count + size - 1) / size))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        // {% paginate collection.products by 12 %}
        let items = try parser.parseExpression()
        guard parser.consume("by") else {
            throw parser.syntaxError("Expected 'by' in paginate")
        }
        let pageSize = try parser.parseExpression()
        try parser.expectEnd()
        return Node(items: items, pageSize: pageSize)
    }
}
