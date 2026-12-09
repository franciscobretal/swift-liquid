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

    private func parseCustomTag(_ head: TagHead) throws -> ParsedNode? {
        let environment = context.environment
        guard !environment.tags.isEmpty, let tag = environment.tags[context.text(head.name)] else {
            return nil
        }
        let location = context.location(at: head.offset)
        let node = try tag.parse(markup: context.text(head.markup), location: location, environment: environment)
        return ParsedNode(node: .custom(node), isBlank: false)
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
