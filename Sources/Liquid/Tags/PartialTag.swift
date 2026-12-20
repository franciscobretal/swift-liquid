extension Parser {
    /// `render 'name'` or `include name`, then optionally `with value` or `for collection`, `as alias`, and keyword
    /// arguments. Shopify reads both tags with its lax regexes in strict mode too, so every mode does; warn mode
    /// records what the strict grammar rejects.
    func parsePartial(_ head: TagHead, isRender: Bool) throws -> PartialNode {
        var strict = expressionParser(head)
        return try context.withShopifyLaxReading(
            strict: { try strict.parsePartial(head, isRender: isRender) },
            lax: { isRender ? try laxParser(head).render() : try laxParser(head).include() })
    }
}

extension ExpressionParser {
    mutating func parsePartial(_ head: TagHead, isRender: Bool) throws -> PartialNode {
        let name = try parsePartialName(isRender: isRender)
        if current.kind == .comma {
            advance()
        }
        let binding = try parsePartialBinding()
        let alias = try parsePartialAlias()
        let arguments = try parsePartialArguments()
        return PartialNode(name: name, binding: binding, alias: alias, arguments: arguments, sourceOffset: head.offset)
    }

    mutating func parsePartialName(isRender: Bool) throws -> PartialName {
        guard isRender else {
            let name = try parseExpression()
            guard case .literal(.string(let literal)) = name else {
                return .dynamic(name)
            }
            return .literal(literal)
        }
        guard current.kind == .string else {
            throw error("Syntax error in tag 'render' - Template name must be a quoted string")
        }
        let name = context.text((current.start + 1)..<(current.end - 1))
        advance()
        return .literal(name)
    }

    mutating func parsePartialBinding() throws -> PartialBinding? {
        if isKeyword(Keyword.with) {
            advance()
            return .with(try parseExpression())
        }
        guard isKeyword(Keyword.forKeyword) else {
            return nil
        }
        advance()
        return .for(try parseExpression())
    }

    mutating func parsePartialAlias() throws -> String? {
        guard isKeyword(Keyword.asKeyword) else {
            return nil
        }
        advance()
        return try consumeIdentifier()
    }

    mutating func parsePartialArguments() throws -> [KeywordArgument] {
        var arguments: [KeywordArgument] = []
        while current.kind != .end {
            if current.kind == .comma {
                advance()
            }
            guard let argument = try parseKeywordArgument() else {
                throw unexpected(expecting: "an argument such as 'name: value'")
            }
            arguments.append(argument)
        }
        return arguments
    }
}

extension Renderer {
    /// `render`: renders the partial in an isolated scope that holds only its arguments, its `with` value (or one
    /// element per render with `for`) and the globals. Its assignments, counters, registers and any `break` stay
    /// inside it, and `include` is not allowed within it, as in Shopify.
    mutating func renderPartial(_ node: PartialNode) throws {
        let call = try startRender(node)
        guard let elements = call.elements else {
            return try renderIsolated(call, value: call.value, loop: nil)
        }
        let index = state.loops.count
        state.loops.append(LoopState(kind: .forLoop(name: call.name), length: elements.count, parent: nil))
        try checkDeadline()
        for position in 0..<elements.count {
            state.offset = node.sourceOffset
            try countIteration()
            state.loops[index].index0 = position
            try renderIsolated(call, value: elements.element(at: position), loop: index)
        }
        state.loops.removeLast()
    }

    @inline(never)
    private mutating func startRender(_ node: PartialNode) throws -> PartialCall {
        try enter(node.sourceOffset)
        let name = try partialName(node.name, tag: "render")
        try chargeName(name, times: Self.nameUses)
        let partial = try loadPartial(name)
        let value = try node.binding.map { try evaluate($0.expression) } ?? .null
        let iterates = node.binding?.isFor == true && value.isCollection
        let alias = node.alias ?? Self.lastComponent(of: name)
        let arguments = try evaluate(node.arguments)
        let scopeCost = arguments.reduce(
            node.binding == nil ? 0 : Self.bindingUses * LiquidValue.textCost(alias.utf8.count)
        ) {
            $0 + 1 + LiquidValue.textCost($1.0.utf8.count)
        }
        return PartialCall(
            partial: partial, name: name, alias: alias, value: value, binding: node.binding, arguments: arguments,
            elements: iterates ? LoopSegment(value, from: 0, to: nil) : nil, scopeCost: scopeCost)
    }

    mutating func renderIsolated(_ call: PartialCall, value: LiquidValue, loop: Int?) throws {
        try charge(call.scopeCost)
        let outerSelf = setSelfAside()
        let saved = isolate(call, value: value, loop: loop)
        _ = try renderPartialBody(call.partial, name: call.name)
        (state.frames, state.counters, state.registers) = (saved.frames, saved.counters, saved.registers)
        (state.includeAllowed, state.loopBase) = (saved.includeAllowed, saved.loopBase)
        restoreSelf(outerSelf)
    }

    @inline(never)
    private mutating func isolate(_ call: PartialCall, value: LiquidValue, loop: Int?) -> IsolatedScope {
        var frame = Frame(loop: loop.map { Frame.LoopObject(isTablerow: false, index: $0) })
        if loop == nil, call.binding?.isFor == true {
            // `for` over a value that is not a collection renders once, with no loop: `forloop` is nil, as in Shopify.
            frame.variables[ByteKey(text: "forloop")] = .null
        }
        for (name, argument) in call.arguments {
            frame.variables[ByteKey(text: name)] = argument
        }
        if call.binding != nil {
            // A nil value leaves an argument of the same name in place, as in Shopify; otherwise the alias is bound
            // to nil, so that the partial reads nil rather than a global of the same name. `self` is left unbound,
            // so that it stays the partial's `self` object, as in Shopify, which never binds a nil value.
            if value != .null || (frame.variables[ByteKey(text: call.alias)] == nil && call.alias != "self") {
                frame.variables[ByteKey(text: call.alias)] = value
            }
        }
        let saved = IsolatedScope(
            frames: state.frames, counters: state.counters, registers: state.registers,
            includeAllowed: state.includeAllowed, loopBase: state.loopBase)
        state.frames = [frame]
        state.counters = [:]
        state.registers = Registers(custom: state.registers.custom)
        state.includeAllowed = false
        state.loopBase = state.loops.count
        return saved
    }

    /// `include`: renders the partial in a new scope of the caller's, so it reads and assigns the caller's
    /// variables. With `with` or `for` an array renders once per element; without a value, the variable named like
    /// the partial is passed. A `break` or `continue` in the partial reaches the caller's loop.
    mutating func renderInclude(_ node: PartialNode) throws -> RenderSignal {
        let call = try startInclude(node)
        var signal = RenderSignal.normal
        let elements: [LiquidValue]
        if case .array(let array) = call.value {
            elements = array
        } else {
            elements = [call.value]
        }
        for element in elements where signal == .normal {
            try beginInclusion(of: element, call, at: node.sourceOffset)
            signal = try renderPartialBody(call.partial, name: call.name)
        }
        state.frames.removeLast()
        return signal
    }

    /// Loads the partial, evaluates what it receives, and pushes the scope it renders in.
    @inline(never)
    private mutating func startInclude(_ node: PartialNode) throws -> PartialCall {
        try enter(node.sourceOffset)
        guard environment.allowsInclude, state.includeAllowed else {
            throw failure(.render, "include usage is not allowed in this context")
        }
        let name = try partialName(node.name, tag: "include")
        try chargeName(name, times: Self.nameUses)
        let partial = try loadPartial(name)
        let value = try node.binding.map { try evaluate($0.expression) } ?? (try variable(named: name))
        state.frames.append(Frame())
        // Each argument is evaluated and bound, so each scores a point, as a filter's arguments do.
        try charge(node.arguments.count)
        for argument in node.arguments {
            try chargeName(argument.name)
            state.frames[state.frames.count - 1].variables[ByteKey(text: argument.name)] = try evaluate(argument.value)
        }
        let alias = node.alias ?? Self.lastComponent(of: name)
        return PartialCall(
            partial: partial, name: name, alias: alias, value: value, binding: node.binding, arguments: [],
            elements: nil, scopeCost: LiquidValue.textCost(alias.utf8.count))
    }

    @inline(never)
    private mutating func beginInclusion(of element: LiquidValue, _ call: PartialCall, at offset: Int) throws {
        if case .array = call.value {
            state.offset = offset
            try countIteration()
        }
        try charge(call.scopeCost)
        state.frames[state.frames.count - 1].variables[ByteKey(text: call.alias)] = element
    }

    private mutating func evaluate(_ arguments: [KeywordArgument]) throws -> [(String, LiquidValue)] {
        try arguments.map { argument in
            try chargeName(argument.name)
            return (argument.name, try evaluate(argument.value))
        }
    }

    /// The partial's name: a literal, or for `include`, a variable holding a string, safe or not, since a name
    /// captured under HTML escaping is safe.
    private mutating func partialName(_ name: PartialName, tag: String) throws -> String {
        switch name {
        case .literal(let literal): return literal
        case .dynamic(let expression):
            guard let name = try evaluate(expression).stringValue else {
                throw failure(.argument, "Argument error in tag '\(tag)' - Illegal template name")
            }
            return name
        }
    }

    /// Renders a partial's nodes as part of this render, counting it against the nesting bound.
    private mutating func renderPartialBody(_ partial: Template, name: String) throws -> RenderSignal {
        let caller = try enterPartial(partial, name: name)
        let observer = state.observer
        observer?.willRenderPartial(named: partial.name)
        defer { observer?.didRenderPartial(named: partial.name) }
        let signal = try renderBlock(partial.nodes)
        state.nesting -= Renderer.partialNesting
        state.partials.removeLast()
        (state.template, state.offset) = caller
        return signal
    }

    /// Enters the partial, scoring ``partialEntryCost`` points each time for setting up its scope, so a template
    /// that renders a partial many times over is bounded by the score however little each entry renders.
    @inline(never)
    private mutating func enterPartial(_ partial: Template, name: String) throws -> (Template, Int) {
        try checkPartialDepth()
        try charge(Self.partialEntryCost)
        try openNesting(Renderer.partialNesting)
        let caller = (state.template, state.offset)
        state.partials.append(name)
        state.template = partial
        return caller
    }

    /// Throws when entering one more partial would nest past ``LiquidLimits/maxPartialDepth``. A partial may render
    /// itself, as recursive menus and comment threads do; this limit and the nesting bound end the recursion.
    private mutating func checkPartialDepth() throws {
        guard state.partials.count < state.limits.maxPartialDepth else {
            throw failure(
                .limitExceeded(.partialDepth),
                "Partials nest more than the limit of \(state.limits.maxPartialDepth) levels")
        }
    }

    /// The partial called `name`: loaded once per render from the environment's ``PartialSource``, after the depth
    /// is checked, and parsed within the render's limits, its bytes counted towards the render score.
    mutating func loadPartial(_ name: String) throws -> Template {
        try checkPartialDepth()
        if let loaded = state.loadedPartials[ByteKey(text: name)] {
            return loaded
        }
        guard let source = environment.partials else {
            throw failure(.render, "Could not find partial '\(name)': the environment has no partial source")
        }
        let content: PartialContent?
        do {
            content = try source.partial(named: name)
        } catch {
            throw located(error, at: state.offset)
        }
        try checkDeadline()
        let partial = try template(from: content, name: name)
        state.loadedPartials[ByteKey(text: name)] = partial
        return partial
    }

    private mutating func template(from content: PartialContent?, name: String) throws -> Template {
        switch content {
        case .template(let template):
            return template
        case .source(let text):
            try charge(1 + text.utf8.count / Self.sourceBytesPerPoint)
            return try environment.parse(text, name: name, limits: state.limits)
        case nil:
            throw failure(.render, "Could not find partial '\(name)'")
        }
    }

    /// What entering a partial scores, beside its tag and the nodes it renders: setting up its scope, isolated or
    /// not, and finding it among the loaded partials take about as long as this many nodes.
    static let partialEntryCost = 16

    /// How many bytes of partial source one point of render score pays for. Parsing takes about as long per four
    /// bytes as rendering one node, but the parsed partial is kept for the rest of the render and holds 20 to 30
    /// times its source in memory, so a byte costs a point: the default score lets a render parse about 10 MiB of
    /// partials, which can hold about 300 MiB.
    static let sourceBytesPerPoint = 1

    /// How many times a call reads its partial's name whole: to find the loaded partial, to find and bind the
    /// alias it is bound to, and to record it on the stack of partials.
    static let nameUses = 4

    /// How many times `render` hashes the alias its value is bound to: once to see whether an argument holds it,
    /// once to bind it.
    static let bindingUses = 2

    /// The name a partial's value is passed under by default: the last part of its path.
    static func lastComponent(of name: String) -> String {
        guard let slash = name.utf8.lastIndex(of: UInt8(ascii: "/")) else {
            return name
        }
        return String(name[name.utf8.index(after: slash)...])
    }
}

extension PartialBinding {
    /// Whether this is `for`.
    fileprivate var isFor: Bool {
        guard case .for = self else {
            return false
        }
        return true
    }

    /// The value bound.
    fileprivate var expression: Expression {
        switch self {
        case .with(let expression), .for(let expression): expression
        }
    }
}

extension LiquidValue {
    /// Whether `render … for` iterates the value: an array, an object, a range or a drop with elements.
    fileprivate var isCollection: Bool {
        switch resolvedForOutput {
        case .array, .object, .range: true
        case .drop(let drop): drop.base.liquidElements != nil
        default: false
        }
    }
}
