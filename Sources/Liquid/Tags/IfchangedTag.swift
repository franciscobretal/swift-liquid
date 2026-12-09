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

extension Renderer {
    /// `{% ifchanged %}…{% endifchanged %}`: renders the body aside and writes it only when it differs from what the
    /// last `ifchanged` of the render wrote.
    func renderIfchanged(_ body: [Node]) throws -> RenderSignal {
        try countNode()
        var aside = OutputBuffer()
        aside.limit = output.limit - output.byteCount
        aside.limitKind = output.limitKind
        beginAside(aside)
        let signal = try renderBlock(body)
        try writeIfChanged(endAside())
        return signal
    }

    @inline(never)
    private func writeIfChanged(_ text: String) throws {
        guard text != state.lastIfchanged else {
            return
        }
        state.lastIfchanged = text
        try write(text)
    }
}
