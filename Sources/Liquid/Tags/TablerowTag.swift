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

extension Renderer {
    /// `tablerow`: an HTML table row per `cols` cells, one cell per element, with `tablerowloop` in scope. A `nil` or
    /// `false` collection writes nothing; any other writes at least one row. `break` ends the table; `continue`
    /// ends the cell. `cols`, `limit` and `offset` are read with Ruby's `to_i`, as Shopify reads them.
    func renderTablerow(_ node: TablerowNode) throws {
        guard let run = try startTablerow(node) else {
            return
        }
        try renderLoop(run)
        state.offset = node.sourceOffset
        try write("</tr>\n")
    }

    @inline(never)
    private func startTablerow(_ node: TablerowNode) throws -> LoopRun? {
        try enter(node.sourceOffset)
        let collection = try evaluate(node.collection)
        guard collection.isTruthy else {
            return nil
        }
        let from = try node.offset.map { try truncatedInteger(try evaluate($0)) } ?? 0
        let to = try node.limit.map { try tablerowLimit($0, from: from) }
        let segment = LoopSegment(collection, from: from, to: to)
        let columns = try node.columns.map { try truncatedInteger(try evaluate($0)) } ?? segment.count
        try write("<tr class=\"row1\">\n")
        let loop = LoopState(kind: .tablerow(columns: columns), length: segment.count, parent: nil)
        return startLoop(segment, loop, variable: node.variable, body: node.body, sourceOffset: node.sourceOffset)
    }

    private func tablerowLimit(_ expression: Expression, from: Int) throws -> Int {
        let (to, overflow) = try truncatedInteger(try evaluate(expression)).addingReportingOverflow(from)
        guard !overflow else {
            throw failure(.render, "The table's offset and limit overflow")
        }
        return to
    }

    /// One cell: the body between `<td>` and `</td>`, then a new row after the last column.
    func renderCell(_ body: [Node]) throws -> RenderSignal {
        try openCell()
        return try closeCell(after: try renderBlock(body))
    }

    @inline(never)
    private func openCell() throws {
        try write("<td class=\"col")
        try write(String(state.loops[state.loops.count - 1].column))
        try write("\">")
    }

    /// Closes the cell, and turns a `continue`, which only ends the cell, into going on with the next one.
    @inline(never)
    private func closeCell(after signal: RenderSignal) throws -> RenderSignal {
        let loop = state.loops[state.loops.count - 1]
        try write("</td>")
        if loop.endsRow(after: signal) {
            try write("</tr>\n<tr class=\"row")
            try write(String(loop.nextRow))
            try write("\">")
        }
        guard case .break = signal else {
            return .normal
        }
        return .break
    }
}
