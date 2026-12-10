import Liquid

/// `{% chunk items by size %}…{% else %}…{% endchunk %}`: renders its body once per group of `size` items, with the
/// group in `chunk`, or the `else` body when there are no items. `break` and `continue` work as in `for`.
struct ChunkBlock: LiquidBlock {
    static let name = "chunk"
    static let clauseNames: Set<String> = ["else"]

    struct Node: LiquidNode {
        let items: LiquidExpression
        let size: LiquidExpression
        let body: LiquidBody
        let empty: LiquidBody?

        func render(into context: inout RenderContext) throws {
            guard case .array(let items) = try context.evaluate(items), !items.isEmpty else {
                if let empty {
                    try context.render(empty)
                }
                return
            }
            guard case .int(let size) = try context.evaluate(size), size > 0 else {
                throw LiquidError(kind: .argument, message: "chunk size must be a positive integer", location: nil)
            }
            for start in stride(from: 0, to: items.count, by: size) {
                try context.countIteration()
                let chunk = Array(items[start..<min(start + size, items.count)])
                try context.render(body, with: ["chunk": .array(chunk)])
                if context.interrupt == .break {
                    break
                }
                context.interrupt = nil
            }
            context.interrupt = nil
        }

        /// The body sees each group as `chunk`, so analysis must not report it as a global.
        func analyze(into analysis: inout NodeAnalysis) {
            analysis.read(items)
            analysis.read(size)
            analysis.analyze(body, with: ["chunk"])
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        let items = try parser.parseExpression()
        guard parser.consume("by") else {
            throw parser.syntaxError("Expected 'by' in chunk, as in {% chunk products by 3 %}")
        }
        let size = try parser.parseExpression()
        try parser.expectEnd()
        guard parser.clauses.count <= 1 else {
            throw parser.clauses[1].parser.syntaxError("chunk takes one else")
        }
        return Node(items: items, size: size, body: parser.body, empty: parser.clauses.first?.body)
    }
}
