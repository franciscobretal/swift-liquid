/// `if` and `unless`: branches until the end tag. As in Shopify, `elsif` and `else` may follow an `else`; the first
/// branch that holds renders.
struct ConditionalBuilder: BlockBuilder {
    let opening: TagHead
    let isUnless: Bool
    private var branches: [ConditionalBranch] = []
    private var isBlank = true
    private var condition: Condition?
    private var branchOffset: Int

    var blockName: String {
        isUnless ? "unless" : "if"
    }

    init(opening: TagHead, isUnless: Bool, parser: Parser) throws {
        self.opening = opening
        self.isUnless = isUnless
        branchOffset = opening.offset
        condition = try parser.parseCondition(opening, tagName: isUnless ? "unless" : "if")
    }

    mutating func endSection(_ body: ParsedBody, at next: TagHead, parser: Parser) throws -> Bool {
        branches.append(ConditionalBranch(condition: condition, body: body.nodes, sourceOffset: branchOffset))
        isBlank = isBlank && body.isBlank
        guard next.keyword != (isUnless ? .endunless : .endif) else {
            return true
        }
        condition = try branchCondition(next, parser: parser)
        branchOffset = next.offset
        return false
    }

    /// The condition of an `elsif`, or `nil` for an `else`; any other tag is an error.
    private func branchCondition(_ head: TagHead, parser: Parser) throws -> Condition? {
        switch head.keyword {
        case .elsif: return try parser.parseCondition(head, tagName: "elsif")
        case .elseTag: return nil
        default: throw parser.unexpectedTag(head, inBlock: blockName)
        }
    }

    func build(parser: Parser) -> ParsedNode {
        let finished = branches.map {
            ConditionalBranch(
                condition: $0.condition, body: parser.strippingBlank($0.body, if: isBlank),
                sourceOffset: $0.sourceOffset)
        }
        let node = ConditionalNode(branches: finished, sourceOffset: opening.offset)
        return ParsedNode(node: isUnless ? .unless(node) : .if(node), isBlank: isBlank)
    }
}

extension Parser {
    func parseCondition(_ head: TagHead, tagName: String) throws -> Condition {
        var strict = expressionParser(head)
        return try context.withLaxFallback(
            strict: {
                let condition = try strict.parseCondition()
                try strict.expectEnd()
                return condition
            },
            lax: { try laxParser(head).condition(tagName: tagName) }
        )
    }
}
