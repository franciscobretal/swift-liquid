/// Builds the syntax tree in one pass over the tokens the lexer hands out, keeping open blocks on an explicit stack
/// so that nesting blocks never recurses. The depth limit is checked before each block is pushed; expressions, parsed
/// by recursive descent, check the same limit on their own.
struct Parser {
    let context: ParseContext

    func parseDocument() throws -> [Node] {
        var lexer = Lexer(context: context)
        var root = ParsedBody()
        var stack: [OpenBlock] = []
        while let token = try lexer.next() {
            try parse(token, root: &root, stack: &stack)
        }
        if let unclosed = stack.last {
            throw neverClosed(unclosed.builder)
        }
        return root.nodes
    }

    // MARK: Tokens

    private func parse(_ token: Token, root: inout ParsedBody, stack: inout [OpenBlock]) throws {
        switch token.kind {
        case .text(let range):
            append(
                ParsedNode(node: .text(context.text(range), offset: token.offset), isBlank: context.isBlank(range)),
                &root, &stack)
        case .output(let markup):
            let output = OutputNode(
                value: try parseFilteredMarkup(markup, tagOffset: token.offset), sourceOffset: token.offset)
            append(ParsedNode(node: .output(output), isBlank: false), &root, &stack)
        case .tag(let name, let markup):
            let keyword = TagKeyword.classify(name, in: context.source)
            try parseTag(TagHead(name: name, markup: markup, offset: token.offset, keyword: keyword), &root, &stack)
        case .verbatim(let tag, let body, let markup):
            if let node = try parseVerbatim(tag, body: body, markup: markup, offset: token.offset) {
                append(node, &root, &stack)
            }
        case .verbatimBlock(let markup, let body):
            append(
                try parseVerbatimBlock(markup: markup, body: body, at: token.offset, depth: stack.count), &root, &stack)
        case .comment:
            break
        case .liquidStart:
            try push(LiquidBuilder(opening: liquidHead(token.offset)), &stack)
        case .liquidEnd:
            try closeLiquid(&root, &stack)
        }
    }

    private func parseTag(_ head: TagHead, _ root: inout ParsedBody, _ stack: inout [OpenBlock]) throws {
        if head.keyword == .inlineComment {
            try validateInlineComment(head)
        } else if let builder = try openBlock(head) {
            try push(builder, &stack)
        } else if let node = try parseInlineTag(head) {
            append(node, &root, &stack)
        } else {
            try endSection(at: head, &root, &stack)
        }
    }

    // MARK: The block stack

    private func append(_ node: ParsedNode, _ root: inout ParsedBody, _ stack: inout [OpenBlock]) {
        guard !stack.isEmpty else {
            root.append(node)
            return
        }
        stack[stack.count - 1].body.append(node)
    }

    private func push(_ builder: any BlockBuilder, _ stack: inout [OpenBlock]) throws {
        guard stack.count < context.maxDepth else {
            throw context.depthExceeded(at: builder.opening.offset)
        }
        stack.append(OpenBlock(builder: builder))
    }

    /// Hands a tag this parser does not open or parse inline (`else`, `when`, an end tag, an unknown tag) to the
    /// innermost block, which accepts it, closes on it, or rejects it.
    private func endSection(at head: TagHead, _ root: inout ParsedBody, _ stack: inout [OpenBlock]) throws {
        guard var open = stack.popLast() else {
            throw outerTagError(head)
        }
        let closes = try open.builder.endSection(open.body, at: head, parser: self)
        guard closes else {
            open.body = ParsedBody()
            stack.append(open)
            return
        }
        append(try open.builder.build(parser: self), &root, &stack)
    }

    private func closeLiquid(_ root: inout ParsedBody, _ stack: inout [OpenBlock]) throws {
        guard let open = stack.popLast() else {
            return
        }
        guard var liquid = open.builder as? LiquidBuilder else {
            throw neverClosed(open.builder)
        }
        liquid.body = open.body
        append(liquid.build(parser: self), &root, &stack)
    }

    private func liquidHead(_ offset: Int) -> TagHead {
        TagHead(name: offset..<offset, markup: offset..<offset, offset: offset, keyword: nil)
    }

    // MARK: Errors

    func neverClosed(_ builder: any BlockBuilder) -> ParseFailure {
        ParseFailure.syntax("'\(builder.blockName)' tag was never closed", at: builder.opening.offset)
    }

    /// The error for a tag a block does not accept, worded as Shopify words it.
    func unexpectedTag(_ head: TagHead, inBlock blockName: String) -> ParseFailure {
        let name = context.text(head.name)
        if head.keyword == .elseTag {
            return ParseFailure.syntax("\(blockName) tag does not expect 'else' tag", at: head.offset)
        }
        if name.hasPrefix("end") {
            let message = "'\(name)' is not a valid delimiter for \(blockName) tags. use end\(blockName)"
            return ParseFailure.syntax(message, at: head.offset)
        }
        return ParseFailure.syntax("Unknown tag '\(name)'", at: head.offset)
    }

    func outerTagError(_ head: TagHead) -> ParseFailure {
        let name = context.text(head.name)
        switch head.keyword {
        case .elseTag, .elsif, .when:
            return ParseFailure.syntax("Unexpected outer '\(name)' tag", at: head.offset)
        default:
            return ParseFailure.syntax("Unknown tag '\(name)'", at: head.offset)
        }
    }

    // MARK: Markup

    /// The node for `raw`, or `nil` for `doc`, which renders nothing.
    private func parseVerbatim(_ tag: VerbatimTag, body: Range<Int>, markup: Range<Int>, offset: Int) throws
        -> ParsedNode?
    {
        guard context.isBlank(markup) else {
            let message = "Syntax Error in '\(tag.name)' - Valid syntax: {% \(tag.name) %}{% end\(tag.name) %}"
            throw ParseFailure.syntax(message, at: offset)
        }
        guard tag == .raw else {
            return nil
        }
        return ParsedNode(node: .raw(context.text(body), offset: offset), isBlank: body.isEmpty)
    }

    /// A host's block whose body is kept as written. It takes a level of nesting, as any block does, and is blank
    /// when its body is empty, as `raw` is.
    private func parseVerbatimBlock(markup: Range<Int>, body: Range<Int>, at offset: Int, depth: Int) throws
        -> ParsedNode
    {
        guard depth < context.maxDepth else {
            throw context.depthExceeded(at: offset)
        }
        let head = TagHead(name: context.tagName(at: offset), markup: markup, offset: offset, keyword: nil)
        guard let block = context.environment.verbatimBlocks[context.text(head.name)] else {
            throw ParseFailure.syntax("Unknown tag '\(context.text(head.name))'", at: offset)
        }
        let parts = CustomParts()
        let text = context.text(body)
        let nodes: [Node] = body.isEmpty ? [] : [.text(text, offset: body.lowerBound)]
        var tagParser = TagParser(
            context: context, head: head, parts: parts, body: LiquidBody(nodes: nodes, owner: parts.owner),
            verbatimBody: text)
        return try parseCustom(block, &tagParser, at: offset, isBlank: body.isEmpty)
    }

    /// Shopify requires every line of an inline comment after the first to start with `#`.
    private func validateInlineComment(_ head: TagHead) throws {
        let scanner = LaxScanner(source: context.source)
        var index = head.markup.lowerBound
        while let newline = context.source[index..<head.markup.upperBound].firstIndex(of: ASCII.newline) {
            index = scanner.skipWhitespace(from: newline, to: head.markup.upperBound)
            guard index == head.markup.upperBound || context.source[index] == ASCII.hash else {
                let message = "Syntax error in tag '#' - Each line of comments must be prefixed by the '#' character"
                throw ParseFailure.syntax(message, at: head.offset)
            }
        }
    }

    /// Variable markup, `value | filters`, with lax recovery outside strict mode.
    func parseFilteredMarkup(_ markup: Range<Int>, tagOffset: Int) throws -> FilteredExpression {
        let context = self.context
        return try context.withLaxFallback(
            strict: {
                var parser = ExpressionParser(context: context, markup: markup)
                return try parser.parseFilteredExpressionToEnd()
            },
            lax: { try LaxParser(context: context, markup: markup, tagOffset: tagOffset).variable() }
        )
    }

    func expressionParser(_ head: TagHead) -> ExpressionParser {
        ExpressionParser(context: context, markup: head.markup)
    }

    func laxParser(_ head: TagHead) -> LaxParser {
        LaxParser(context: context, markup: head.markup, tagOffset: head.offset)
    }

    /// Drops the text of a block whose bodies are all blank, as Shopify does.
    func strippingBlank(_ nodes: [Node], if isBlank: Bool) -> [Node] {
        isBlank ? nodes.filter { !$0.isText } : nodes
    }
}
