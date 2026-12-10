/// `capture name` and its body. The name is the leftmost ``VariableSignature`` in the markup, as in Shopify.
struct CaptureBuilder: BlockBuilder {
    let opening: TagHead
    let blockName = "capture"
    private let name: String
    private var body: [Node] = []

    init(opening: TagHead, parser: Parser) throws {
        self.opening = opening
        guard let name = VariableSignature(source: parser.context.source).first(in: opening.markup) else {
            throw ParseFailure.syntax("Syntax Error in 'capture' - Valid syntax: capture [var]", at: opening.offset)
        }
        self.name = parser.context.text(name)
    }

    mutating func endSection(_ section: ParsedBody, at next: TagHead, parser: Parser) throws -> Bool {
        guard next.keyword == .endcapture else {
            throw parser.unexpectedTag(next, inBlock: blockName)
        }
        body = section.nodes
        return true
    }

    func build(parser: Parser) -> ParsedNode {
        ParsedNode(node: .capture(CaptureNode(name: name, body: body, sourceOffset: opening.offset)), isBlank: true)
    }
}

extension Renderer {
    /// `{% capture name %}…{% endcapture %}`: renders the body aside, counting its bytes against what this render may
    /// still assign (``LiquidLimits/maxAssignBytes``) as it is written, and sets the variable in the template's
    /// outermost scope. A `break` or `continue` in the body still reaches the enclosing loop, as in Shopify.
    ///
    /// Under ``OutputEscaping/html`` the body's values were already escaped as they were written, so the captured
    /// text is safe: writing it again must not escape it twice.
    mutating func renderCapture(_ node: CaptureNode) throws -> RenderSignal {
        try enter(node.sourceOffset)
        beginCapture()
        let signal = try renderBlock(node.body)
        try finishCapture(node)
        return signal
    }

    /// Apart from ``renderCapture(_:)``, whose frame stays on the stack while the body renders: a debug build copies
    /// the render state to read a value computed from it.
    @inline(never)
    private mutating func beginCapture() {
        beginAside(.assignment(limit: state.remainingAssignBytes))
    }

    @inline(never)
    private mutating func finishCapture(_ node: CaptureNode) throws {
        let text = endAside()
        state.offset = node.sourceOffset
        try chargeAssignment(text.utf8.count)
        try chargeName(node.name)
        state.frames[0].variables[ByteKey(text: node.name)] = state.escapesHTML ? .safe(text) : .string(text)
    }
}
