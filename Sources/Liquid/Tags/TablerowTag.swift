/// `tablerow item in collection cols: n limit: n offset: n` and its body. Strict mode rejects an attribute other than
/// `cols`, `limit` and `offset`; lax and warn modes ignore it, and read markup the strict grammar rejects with
/// Shopify's lax regexes.
struct TablerowBuilder: BlockBuilder {
    let opening: TagHead
    let blockName = "tablerow"
    private let header: TablerowHeader
    private var body = ParsedBody()

    init(opening: TagHead, parser: Parser) throws {
        self.opening = opening
        var strict = parser.expressionParser(opening)
        header = try parser.context.withLaxFallback(
            strict: { try strict.parseTablerowHeader() }, lax: { try parser.laxParser(opening).tablerowHeader() })
    }

    mutating func endSection(_ section: ParsedBody, at next: TagHead, parser: Parser) throws -> Bool {
        guard next.keyword == .endtablerow else {
            throw parser.unexpectedTag(next, inBlock: blockName)
        }
        body = section
        return true
    }

    func build(parser: Parser) -> ParsedNode {
        let node = TablerowNode(
            variable: header.variable,
            collection: header.collection,
            columns: header.columns,
            limit: header.limit,
            offset: header.offset,
            body: parser.strippingBlank(body.nodes, if: body.isBlank),
            sourceOffset: opening.offset
        )
        return ParsedNode(node: .tablerow(node), isBlank: body.isBlank)
    }
}

extension ExpressionParser {
    /// `name in expression`, then `name: value` attributes, each optionally preceded by a comma.
    mutating func parseTablerowHeader() throws -> TablerowHeader {
        let variable = try consumeIdentifier()
        guard isIdentifier(Keyword.inKeyword) else {
            throw error("Syntax Error in 'table_row loop' - Valid syntax: table_row [item] in [collection] cols=3")
        }
        advance()
        var header = TablerowHeader(variable: variable, collection: try parseExpression())
        while current.kind != .end {
            if current.kind == .comma {
                advance()
            }
            try parseTablerowAttribute(into: &header)
        }
        return header
    }

    private mutating func parseTablerowAttribute(into header: inout TablerowHeader) throws {
        guard current.kind == .identifier, peek().kind == .colon else {
            throw unexpected(expecting: "an attribute such as 'cols: 3'")
        }
        let name = current.range
        advance()
        advance()
        let value = try parseExpression()
        guard header.set(name, to: value, in: context) else {
            let message =
                "Invalid attribute '\(context.text(name))' in tablerow. Valid attributes are cols, limit and offset"
            try context.tolerate(ParseFailure.syntax(message, at: name.lowerBound))
            return
        }
    }
}
