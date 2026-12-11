/// `for item in collection reversed limit: n offset: m`, a body, and an optional `else` body. A second `else`
/// replaces the first, as in Shopify.
struct ForBuilder: BlockBuilder {
    let opening: TagHead
    let blockName = "for"
    private let header: ForHeader
    private var body: [Node] = []
    private var elseBody: [Node]?
    private var elseOffset: Int?
    private var isBlank = true

    init(opening: TagHead, parser: Parser) throws {
        self.opening = opening
        header = try parser.parseForHeader(opening)
    }

    mutating func endSection(_ section: ParsedBody, at next: TagHead, parser: Parser) throws -> Bool {
        isBlank = isBlank && section.isBlank
        if elseOffset != nil {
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
        elseOffset = next.offset
        return false
    }

    func build(parser: Parser) -> ParsedNode {
        let node = ForNode(
            variable: Name(header.variable),
            collection: header.collection,
            limit: header.limit,
            offset: header.offset,
            reversed: header.reversed,
            body: parser.strippingBlank(body, if: isBlank),
            elseBody: elseBody.map { parser.strippingBlank($0, if: isBlank) },
            elseOffset: elseOffset ?? opening.offset,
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

extension Renderer {
    /// `for`: renders the body once per element of the collection's segment, in a scope holding the loop variable
    /// and `forloop`, or the `else` body when the segment is empty. The segment's end is remembered for a later
    /// `offset: continue` over the same collection.
    mutating func renderFor(_ node: ForNode) throws -> RenderSignal {
        switch try startFor(node) {
        case .loop(let run):
            try renderLoop(run)
            return .normal
        case .otherwise(let body):
            return try body.map { try renderBlock($0) } ?? .normal
        }
    }

    @inline(never)
    private mutating func startFor(_ node: ForNode) throws -> LoopStart {
        try enter(node.sourceOffset)
        let segment = try forSegment(node)
        guard segment.count > 0 else {
            return .otherwise(node.elseBody)
        }
        let loop = LoopState(kind: .forLoop(name: node.continueKey), length: segment.count, parent: innermostForLoop)
        return .loop(
            startLoop(
                segment, loop, variable: node.variable, body: node.body, sourceOffset: node.sourceOffset))
    }

    /// Each loop records where it ended under its variable and collection's markup, hashing that text: a loop over a
    /// 500 KB literal, started 400,000 times, took two minutes with no limit reached, so the text is scored.
    private mutating func forSegment(_ node: ForNode) throws -> LoopSegment {
        try charge(LiquidValue.textCost(node.continueKey.utf8.count))
        let from = try forOffset(node)
        let collection = try evaluate(node.collection)
        let to = try node.limit.flatMap { try forLimit($0, from: from) }
        let segment = LoopSegment(collection, from: from, to: to, reversed: node.reversed)
        let (end, overflow) = from.addingReportingOverflow(segment.count)
        state.registers.forOffsets[ByteKey(text: node.continueKey)] = overflow ? Int.max : end
        return segment
    }

    private mutating func forOffset(_ node: ForNode) throws -> Int {
        switch node.offset {
        case nil: return 0
        case .continue: return state.registers.forOffsets[ByteKey(text: node.continueKey)] ?? 0
        case .expression(let expression):
            let value = try evaluate(expression)
            if case .null = value {
                return 0
            }
            return try strictInteger(value)
        }
    }

    private mutating func forLimit(_ expression: Expression, from: Int) throws -> Int? {
        let value = try evaluate(expression)
        if case .null = value {
            return nil
        }
        return LoopSegment.end(from: from, limit: try strictInteger(value))
    }

    /// The innermost `for` loop rendering in this template or the `include`s it entered, the parent of a loop that
    /// starts now. Loops outside a partial that `render` entered are not parents of the loops inside it.
    var innermostForLoop: Int? {
        state.loops[state.loopBase...].lastIndex { loop in
            guard case .forLoop = loop.kind else {
                return false
            }
            return true
        }
    }

    /// Pushes the loop and a scope holding its object, ready for ``renderLoop(_:)``.
    @inline(never)
    mutating func startLoop(_ segment: LoopSegment, _ loop: LoopState, variable: Name, body: [Node], sourceOffset: Int)
        -> LoopRun
    {
        let index = state.loops.count
        state.loops.append(loop)
        let isTablerow = loop.isTablerow
        state.frames.append(Frame(loopAt: index, isTablerow: isTablerow, variable: variable))
        return LoopRun(
            segment: segment, loopIndex: index, variable: variable, body: body, isTablerow: isTablerow,
            sourceOffset: sourceOffset)
    }

    /// Renders the loop's body once per element, counting each iteration, then pops what ``startLoop`` pushed. A
    /// `break` from the body ends the loop; a `continue` moves to the next element. The deadline is checked as the
    /// loop starts, since slicing its collection is work the score does not count.
    mutating func renderLoop(_ run: LoopRun) throws {
        try checkDeadline()
        for position in 0..<run.segment.count {
            try beginIteration(run, at: position)
            let signal = run.isTablerow ? try renderCell(run.body) : try renderBlock(run.body)
            guard case .break = signal else {
                continue
            }
            break
        }
        state.frames.removeLast()
        state.loops.removeLast()
    }

    /// Counts the iteration at the loop's tag, so that the loop limit is reported there, and sets the variable.
    @inline(never)
    private mutating func beginIteration(_ run: LoopRun, at position: Int) throws {
        state.offset = run.sourceOffset
        try countIteration()
        state.loops[run.loopIndex].index0 = position
        try chargeName(run.variable)
        state.frames[state.frames.count - 1].element = run.segment.element(at: position)
    }
}
