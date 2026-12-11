extension Parser {
    /// The builder for a block tag, or `nil` when `head` does not open a block.
    func openBlock(_ head: TagHead) throws -> (any BlockBuilder)? {
        switch head.keyword {
        case .ifTag: return try ConditionalBuilder(opening: head, isUnless: false, parser: self)
        case .unless: return try ConditionalBuilder(opening: head, isUnless: true, parser: self)
        case .caseTag: return try CaseBuilder(opening: head, parser: self)
        case .forTag: return try ForBuilder(opening: head, parser: self)
        case .tablerow: return try TablerowBuilder(opening: head, parser: self)
        case .capture: return try CaptureBuilder(opening: head, parser: self)
        case .ifchanged: return IfchangedBuilder(opening: head)
        case nil: return customBlock(head)
        default: return nil
        }
    }

    /// The node for a tag without a body, or `nil` for a delimiter or an unknown tag.
    func parseInlineTag(_ head: TagHead) throws -> ParsedNode? {
        switch head.keyword {
        case .assign: return try parseAssign(head)
        case .echo: return try parseEcho(head)
        case .cycle: return try parseCycle(head)
        case .increment: return ParsedNode(node: .increment(counter(head)), isBlank: false)
        case .decrement: return ParsedNode(node: .decrement(counter(head)), isBlank: false)
        case .breakTag: return ParsedNode(node: .break(head.offset), isBlank: false)
        case .continueTag: return ParsedNode(node: .continue(head.offset), isBlank: false)
        case .render: return ParsedNode(node: .render(try parsePartial(head, isRender: true)), isBlank: false)
        case .include: return ParsedNode(node: .include(try parsePartial(head, isRender: false)), isBlank: false)
        case nil: return try parseCustomTag(head)
        default: return nil
        }
    }

    /// A custom tag without a body, parsed by the host.
    private func parseCustomTag(_ head: TagHead) throws -> ParsedNode? {
        guard let (name, tag) = customTag(head) else {
            return nil
        }
        var tagParser = TagParser(
            context: context, name: name, markup: head.markup, offset: head.offset, parts: CustomParts())
        return try parseCustom(tag, &tagParser, at: head.offset, isBlank: false)
    }

    /// The builder of a custom block, or `nil` when `head` does not open one.
    private func customBlock(_ head: TagHead) -> (any BlockBuilder)? {
        guard let (name, tag) = customTag(head), let block = tag as? any LiquidBlock.Type else {
            return nil
        }
        return CustomBlockBuilder(
            opening: head, tag: block, name: name, clauseNames: context.environment.clauseNames[name] ?? [])
    }

    /// The host's tag `head` names, with the name it is written with, built once for the lookup and the tag.
    private func customTag(_ head: TagHead) -> (name: String, tag: any LiquidTag.Type)? {
        let tags = context.environment.tags
        guard !tags.isEmpty else {
            return nil
        }
        let name = context.text(head.name)
        return tags[name].map { (name, $0) }
    }

    /// Calls the host's parser. A ``LiquidError`` it throws without a location is located at the tag, and any other
    /// error becomes a syntax error there.
    ///
    /// A tag without a body is never blank, as in Ruby; a block is blank when all its bodies are, so that a blank
    /// block inside `if` or `for` lets them drop the whitespace around it, as Ruby's `Block#blank?` does.
    func parseCustom(
        _ tag: any LiquidTag.Type, _ tagParser: inout TagParser, at offset: Int, isBlank: Bool
    ) throws -> ParsedNode {
        let isBlock = tag is any LiquidBlock.Type
        let bodies = isBlock ? [tagParser.body] + tagParser.clauses.map(\.body) : []
        let clauses = tagParser.clauses.map { CustomClause(name: $0.name, sourceOffset: $0.parser.tagOffset) }
        let node: any LiquidNode
        do {
            node = try tag.parse(&tagParser)
        } catch let error as LiquidError {
            guard error.location == nil else {
                throw error
            }
            throw ParseFailure(kind: error.kind, message: error.message, offset: offset)
        } catch {
            throw ParseFailure.syntax(String(describing: error), at: offset)
        }
        let custom = CustomNode(
            name: tagParser.name, node: node, sourceOffset: offset, owner: tagParser.parts.owner,
            expressions: tagParser.parts.expressions,
            bodies: bodies, clauses: clauses)
        return ParsedNode(node: .custom(custom), isBlank: isBlank)
    }

    private func counter(_ head: TagHead) -> CounterNode {
        CounterNode(
            name: context.text(LaxScanner(source: context.source).trimmed(head.markup)), sourceOffset: head.offset)
    }

    private func parseEcho(_ head: TagHead) throws -> ParsedNode {
        let value = try parseFilteredMarkup(head.markup, tagOffset: head.offset)
        return ParsedNode(node: .echo(OutputNode(value: value, sourceOffset: head.offset)), isBlank: false)
    }
}
