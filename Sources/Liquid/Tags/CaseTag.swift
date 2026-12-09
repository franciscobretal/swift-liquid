/// `case`: the subject, then `when` and `else` blocks in any order until `endcase`. Anything between `case` and the
/// first `when` is parsed and discarded, as in Shopify.
///
/// Shopify reads `case` and `when` with its lax regexes even in strict mode, so `{% case a b %}` switches on `a` in
/// every mode here too; warn mode records a warning for markup the strict grammar rejects.
struct CaseBuilder: BlockBuilder {
    /// What the body being parsed belongs to.
    private enum Section {
        case preamble
        case when([Expression])
        case otherwise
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
        case .when(let values): blocks.append(.when(values, body: body.nodes))
        case .otherwise: blocks.append(.otherwise(body.nodes))
        }
        switch next.keyword {
        case .endcase: return true
        case .when: section = .when(try parser.parseWhenValues(next))
        case .elseTag: section = .otherwise
        default: throw parser.unexpectedTag(next, inBlock: blockName)
        }
        return false
    }

    func build(parser: Parser) -> ParsedNode {
        let finished = blocks.map { block in
            switch block {
            case .when(let values, let body): CaseBlock.when(values, body: parser.strippingBlank(body, if: isBlank))
            case .otherwise(let body): CaseBlock.otherwise(parser.strippingBlank(body, if: isBlank))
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
