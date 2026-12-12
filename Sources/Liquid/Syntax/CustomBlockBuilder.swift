/// A custom block and its body, divided by the clauses it declares. The host parses the whole block once its end
/// tag is reached.
struct CustomBlockBuilder: BlockBuilder {
    let opening: TagHead
    let tag: any LiquidBlock.Type
    /// The name the block is written with, which may be any of the names it is registered under.
    let blockName: String
    let endName: String
    /// The block's clauses, as the environment read them when it accepted the block.
    let clauseNames: Set<String>
    private var body: [Node] = []
    private var clauses: [(head: TagHead, body: [Node])] = []
    private var openClause: TagHead?
    /// Whether every section read so far is blank.
    private var isBlank = true

    init(opening: TagHead, tag: any LiquidBlock.Type, name: String, clauseNames: Set<String>) {
        self.opening = opening
        self.tag = tag
        blockName = name
        endName = "end" + name
        self.clauseNames = clauseNames
    }

    mutating func endSection(_ section: ParsedBody, at next: TagHead, parser: Parser) throws -> Bool {
        let name = parser.context.text(next.name)
        guard name == endName || clauseNames.contains(name) else {
            throw parser.unexpectedTag(next, inBlock: blockName)
        }
        if let openClause {
            clauses.append((openClause, section.nodes))
        } else {
            body = section.nodes
        }
        isBlank = isBlank && section.isBlank
        openClause = next
        return name == endName
    }

    func build(parser: Parser) throws -> ParsedNode {
        let context = parser.context
        let parts = CustomParts()
        let blockClauses = clauses.enumerated().map { position, clause in
            BlockClause(
                parser: TagParser(
                    context: context, name: context.text(clause.head.name), markup: clause.head.markup,
                    offset: clause.head.offset, parts: parts),
                body: LiquidBody(nodes: clause.body, index: position + 1, owner: parts.owner))
        }
        var tagParser = TagParser(
            context: context, name: blockName, markup: opening.markup, offset: opening.offset, parts: parts,
            body: LiquidBody(nodes: body, owner: parts.owner),
            clauses: blockClauses)
        let firstWarning = context.storedWarningCount
        let node = try parser.parseCustom(tag, &tagParser, at: opening.offset, isBlank: isBlank)
        context.placeWarnings(recordedSince: firstWarning)
        return node
    }
}
