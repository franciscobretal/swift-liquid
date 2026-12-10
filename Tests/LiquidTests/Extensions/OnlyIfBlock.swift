import Liquid

/// `{% only_if condition %}…{% otherwise %}…{% endonly_if %}`: a conditional with a clause of its own, which passes a
/// `break` or `continue` in its body on to the enclosing loop.
struct OnlyIfBlock: LiquidBlock {
    static let name = "only_if"
    static let clauseNames: Set<String> = ["otherwise"]

    struct Node: LiquidNode {
        let condition: LiquidExpression
        let body: LiquidBody
        let otherwise: [LiquidBody]

        func render(into context: inout RenderContext) throws {
            if try context.evaluate(condition) == true {
                try context.render(body)
            } else {
                for body in otherwise {
                    try context.render(body)
                }
            }
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        let condition = try parser.parseConditionToEnd()
        for index in parser.clauses.indices {
            try parser.clauses[index].parser.expectEnd()
        }
        return Node(condition: condition, body: parser.body, otherwise: parser.clauses.map(\.body))
    }
}
