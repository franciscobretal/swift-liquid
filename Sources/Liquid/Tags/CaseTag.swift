/// `case`: the subject, then `when` and `else` blocks in any order until `endcase`. Anything between `case` and the
/// first `when` is parsed and discarded, as in Shopify.
///
/// Shopify reads `case` and `when` with its lax regexes even in strict mode, so `{% case a b %}` switches on `a` in
/// every mode here too; warn mode records a warning for markup the strict grammar rejects.
struct CaseBuilder: BlockBuilder {
    /// What the body being parsed belongs to.
    private enum Section {
        case preamble
        case when([Expression], offset: Int)
        case otherwise(offset: Int)
    }

    let opening: TagHead
    let blockName = "case"
    private let subject: Expression
    private var blocks: [CaseBlock] = []
    private var section = Section.preamble
    private var isBlank = true

    init(opening: TagHead, parser: Parser) throws {
        self.opening = opening
        subject = try parser.parseCaseSubject(opening)
    }

    mutating func endSection(_ body: ParsedBody, at next: TagHead, parser: Parser) throws -> Bool {
        isBlank = isBlank && body.isBlank
        switch section {
        case .preamble: break
        case .when(let values, let offset): blocks.append(.when(values, body: body.nodes, offset: offset))
        case .otherwise(let offset): blocks.append(.otherwise(body.nodes, offset: offset))
        }
        switch next.keyword {
        case .endcase: return true
        case .when: section = .when(try parser.parseWhenValues(next), offset: next.offset)
        case .elseTag: section = .otherwise(offset: next.offset)
        default: throw parser.unexpectedTag(next, inBlock: blockName)
        }
        return false
    }

    func build(parser: Parser) -> ParsedNode {
        let finished = blocks.map { block in
            switch block {
            case .when(let values, let body, let offset):
                CaseBlock.when(values, body: parser.strippingBlank(body, if: isBlank), offset: offset)
            case .otherwise(let body, let offset):
                CaseBlock.otherwise(parser.strippingBlank(body, if: isBlank), offset: offset)
            }
        }
        return ParsedNode(
            node: .case(CaseNode(subject: subject, blocks: finished, sourceOffset: opening.offset)), isBlank: isBlank)
    }
}

extension Parser {
    func parseCaseSubject(_ head: TagHead) throws -> Expression {
        var strict = expressionParser(head)
        return try context.withShopifyLaxReading(
            strict: {
                let subject = try strict.parseExpression()
                try strict.expectEnd()
                return subject
            },
            lax: { try laxParser(head).caseSubject() }
        )
    }

    func parseWhenValues(_ head: TagHead) throws -> [Expression] {
        var strict = expressionParser(head)
        return try context.withShopifyLaxReading(
            strict: {
                var values = [try strict.parseExpression()]
                while strict.current.kind == .comma || strict.isIdentifier(Keyword.or) {
                    strict.advance()
                    values.append(try strict.parseExpression())
                }
                try strict.expectEnd()
                return values
            },
            lax: { try laxParser(head).whenValues() }
        )
    }
}

extension Renderer {
    /// `case`: each `when` value is compared with the subject in order, and every one that is equal renders its
    /// block then and there, once per matching value, as in Shopify; an `else` renders when no `when` before it
    /// matched. A body that assigns the subject changes what later values compare with.
    mutating func renderCase(_ node: CaseNode) throws -> RenderSignal {
        try enter(node.sourceOffset)
        var matched = false
        for block in node.blocks {
            let signal = try renderCaseBlock(block, of: node, matched: &matched)
            guard case .normal = signal else {
                return signal
            }
        }
        return .normal
    }

    private mutating func renderCaseBlock(_ block: CaseBlock, of node: CaseNode, matched: inout Bool) throws
        -> RenderSignal
    {
        switch block {
        case .when(let values, let body, _):
            for value in values where try whenMatches(value, node) {
                matched = true
                let signal = try renderBlock(body)
                guard case .normal = signal else {
                    return signal
                }
            }
            return .normal
        case .otherwise(let body, _):
            return matched ? .normal : try renderBlock(body)
        }
    }

    /// Compares one `when` value with the subject, at the `case` tag.
    @inline(never)
    private mutating func whenMatches(_ value: Expression, _ node: CaseNode) throws -> Bool {
        state.offset = node.sourceOffset
        return try equal(node.subject, value)
    }
}
