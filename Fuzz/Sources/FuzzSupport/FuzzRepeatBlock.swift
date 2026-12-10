import Liquid

/// `{% repeat count %}…{% else %}…{% endrepeat %}`: a custom block that renders its body once per iteration through
/// ``RenderContext``, so that the fuzzers reach the extension API's loops, scopes and interrupts.
struct FuzzRepeatBlock: LiquidBlock {
    static let name = "repeat"
    static let clauseNames: Set<String> = ["else"]

    struct Node: LiquidNode {
        let count: LiquidExpression
        let body: LiquidBody
        let otherwise: LiquidBody?

        func render(into context: inout RenderContext) throws {
            guard case .int(let count) = try context.evaluate(count), count > 0 else {
                if let otherwise {
                    try context.render(otherwise)
                }
                return
            }
            for index in 1...count {
                guard try context.renderIteration(body, with: ["index": .int(index)]) else {
                    break
                }
            }
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        let count = try parser.parseExpression()
        try parser.expectEnd()
        guard parser.clauses.count <= 1 else {
            throw parser.clauses[1].parser.syntaxError("repeat takes one else")
        }
        return Node(count: count, body: parser.body, otherwise: parser.clauses.first?.body)
    }
}
