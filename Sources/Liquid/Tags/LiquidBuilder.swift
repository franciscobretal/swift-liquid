/// `{% liquid %}`, open until its `liquidEnd` token. Its lines may not close blocks opened outside it.
struct LiquidBuilder: BlockBuilder {
    let opening: TagHead
    let blockName = "liquid"
    var body = ParsedBody()

    mutating func endSection(_ section: ParsedBody, at next: TagHead, parser: Parser) throws -> Bool {
        throw parser.outerTagError(next)
    }

    func build(parser: Parser) -> ParsedNode {
        ParsedNode(node: .liquid(body.nodes, offset: opening.offset), isBlank: body.isBlank)
    }
}
