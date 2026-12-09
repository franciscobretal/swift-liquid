/// `for item in collection reversed limit: n offset: m`, a body, and an optional `else` body. A second `else`
/// replaces the first, as in Shopify.
struct ForBuilder: BlockBuilder {
    let opening: TagHead
    let blockName = "for"
    private let header: ForHeader
    private var body: [Node] = []
    private var elseBody: [Node]?
    private var inElse = false
    private var isBlank = true

    init(opening: TagHead, parser: Parser) throws {
        self.opening = opening
        header = try parser.parseForHeader(opening)
    }

    mutating func endSection(_ section: ParsedBody, at next: TagHead, parser: Parser) throws -> Bool {
        isBlank = isBlank && section.isBlank
        if inElse {
            elseBody = section.nodes
        } else {
            body = section.nodes
        }
        guard next.keyword != .endfor else {
            return true
        }
        guard next.keyword == .elseTag else {
            throw parser.unexpectedTag(next, inBlock: blockName)
        }
        inElse = true
        return false
    }

    func build(parser: Parser) -> ParsedNode {
        let node = ForNode(
            variable: header.variable,
            collection: header.collection,
            limit: header.limit,
            offset: header.offset,
            reversed: header.reversed,
            body: parser.strippingBlank(body, if: isBlank),
            elseBody: elseBody.map { parser.strippingBlank($0, if: isBlank) },
            continueKey: header.continueKey,
            sourceOffset: opening.offset
        )
        return ParsedNode(node: .for(node), isBlank: isBlank)
    }
}

extension Parser {
    func parseForHeader(_ head: TagHead) throws -> ForHeader {
        var strict = expressionParser(head)
        return try context.withLaxFallback(
            strict: { try strict.parseForHeader() }, lax: { try laxParser(head).forHeader() })
    }
}

extension ExpressionParser {
    /// Shopify's strict `for`: `name in expression reversed? ((,)? (limit|offset): expression)*`.
    ///
    /// As in Shopify, a comma may come before each attribute, so `for a in b, limit: 2` parses, and a comma after the
    /// last one is an error, so `for a in b limit: 2,` falls back to the lax reading in lax and warn modes.
    mutating func parseForHeader() throws -> ForHeader {
        let variable = try consumeIdentifier()
        guard isIdentifier(Keyword.inKeyword) else {
            throw error("For loops require an 'in' clause")
        }
        advance()
        let collectionStart = current.start
        let collection = try parseExpression()
        let collectionText = context.text(collectionStart..<previousEnd)
        let reversed = isIdentifier(Keyword.reversed)
        if reversed {
            advance()
        }
        var limit: Expression?
        var offset: ForOffset?
        while current.kind == .comma || current.kind == .identifier {
            try parseForAttribute(limit: &limit, offset: &offset)
        }
        try expectEnd()
        return ForHeader(
            variable: variable, collection: collection, collectionText: collectionText, limit: limit, offset: offset,
            reversed: reversed)
    }

    private mutating func parseForAttribute(limit: inout Expression?, offset: inout ForOffset?) throws {
        if current.kind == .comma {
            advance()
        }
        let isLimit = isIdentifier(Keyword.limit)
        guard isLimit || isIdentifier(Keyword.offset) else {
            throw error("Invalid attribute in for loop. Valid attributes are limit and offset")
        }
        advance()
        try consume(.colon, "':'")
        let value = try parseExpression()
        if isLimit {
            limit = value
        } else {
            offset = value == .path(VariablePath(root: .key("continue"))) ? .continue : .expression(value)
        }
    }
}
