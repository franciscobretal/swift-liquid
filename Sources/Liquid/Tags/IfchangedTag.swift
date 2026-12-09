/// `ifchanged` and its body.
struct IfchangedBuilder: BlockBuilder {
    let opening: TagHead
    let blockName = "ifchanged"
    private var body = ParsedBody()

    init(opening: TagHead) {
        self.opening = opening
    }

    mutating func endSection(_ section: ParsedBody, at next: TagHead, parser: Parser) throws -> Bool {
        guard next.keyword == .endifchanged else {
            throw parser.unexpectedTag(next, inBlock: blockName)
        }
        body = section
        return true
    }

    func build(parser: Parser) -> ParsedNode {
        ParsedNode(node: .ifchanged(parser.strippingBlank(body.nodes, if: body.isBlank)), isBlank: body.isBlank)
    }
}
