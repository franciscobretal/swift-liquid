extension Renderer {
    /// A custom tag's node, rendered through a ``RenderContext``. An error the node throws, or one it caught from
    /// the context and did not rethrow, fails the render at the tag.
    mutating func renderCustom(_ custom: CustomNode) throws -> RenderSignal {
        try enter(custom.sourceOffset)
        let host = lend()
        var context = RenderContext(host: host, offset: custom.sourceOffset)
        var thrown: (any Error)?
        do {
            try custom.node.render(into: &context)
        } catch {
            thrown = error
        }
        takeBack(from: host)
        if let failure = context.failure ?? thrown {
            throw located(failure, at: custom.sourceOffset)
        }
        state.offset = custom.sourceOffset
        return context.interrupt?.signal ?? .normal
    }

    /// An expression a custom tag parsed, counted as one node.
    mutating func evaluateCustom(_ expression: LiquidExpression) throws -> LiquidValue {
        try countNode()
        switch expression.storage {
        case .value(let value): return try evaluate(value)
        case .condition(let condition): return .bool(try holds(condition))
        }
    }

    /// The variable `name` as a custom tag reads it from the scopes alone, counted as one node.
    mutating func scopedVariableCustom(named name: String) throws -> LiquidValue? {
        try countNode()
        return try scopedVariable(named: name)
    }

    /// `value` written by a custom tag, counted as one node and then by its size.
    mutating func writeCustom(_ value: LiquidValue) throws {
        try countNode()
        try writeValue(value)
    }

    /// `value` assigned by a custom tag to the outermost scope, as `assign` does.
    mutating func assignCustom(_ value: LiquidValue, to name: String) throws {
        try countNode()
        try chargeAssignment(value.assignCost)
        try chargeName(name)
        state.frames[0].variables[ByteKey(text: name)] = value
    }

    /// A custom block's body, in a scope holding `variables` when there are any. It nests ``customBodyNesting``
    /// levels: the body's, and one for the host's frames, whose size the engine cannot know, that stay on the stack
    /// while it renders. ``RenderContext`` scores the point each call costs before it calls this.
    @inline(never)
    mutating func renderCustomBody(_ body: LiquidBody, with variables: [String: LiquidValue], at offset: Int) throws
        -> RenderSignal
    {
        try openNesting(Self.customBodyNesting - 1)
        if !variables.isEmpty {
            state.frames.append(Frame(named: variables))
        }
        let signal = try renderBlock(body.nodes)
        if !variables.isEmpty {
            state.frames.removeLast()
        }
        state.nesting -= Self.customBodyNesting - 1
        state.offset = offset
        return signal
    }

    /// The partial `name`, rendered for a custom node as `render` renders one: loaded through the render's partial
    /// cache within ``LiquidLimits/maxPartialDepth``, in an isolated scope holding `variables` and the globals, its
    /// name and each variable scored as `render` scores its name and arguments. It nests as many levels as a `render`
    /// partial, so that a chain of custom tags' partials reaches ``LiquidLimits/maxPartialDepth`` at the default
    /// limits as a chain of `render` does; the host's frames below it are covered by the margin the stack-depth tests
    /// measure. ``RenderContext`` scores the point each call costs before it calls this.
    @inline(never)
    mutating func renderCustomPartial(named name: String, with variables: [String: LiquidValue], at offset: Int)
        throws
    {
        state.offset = offset
        try chargeName(name, times: Self.nameUses)
        let partial = try loadPartial(name)
        let arguments = try variables.sorted { $0.key < $1.key }.map { variable in
            try chargeName(variable.key)
            return (variable.key, variable.value)
        }
        let scopeCost = arguments.reduce(0) { $0 + 1 + LiquidValue.textCost($1.0.utf8.count) }
        let call = PartialCall(
            partial: partial, name: name, alias: name, value: .null, binding: nil, arguments: arguments,
            elements: nil, scopeCost: scopeCost)
        try renderIsolated(call, value: .null, loop: nil)
        state.offset = offset
    }

    /// A custom block's body rendered aside, as `capture` renders its body, bounded by what the render may still
    /// assign.
    @inline(never)
    mutating func captureCustomBody(_ body: LiquidBody, with variables: [String: LiquidValue], at offset: Int) throws
        -> (LiquidValue, RenderSignal)
    {
        beginAside(.assignment(limit: state.remainingAssignBytes))
        let signal = try renderCustomBody(body, with: variables, at: offset)
        let text = endAside()
        try chargeAssignment(text.utf8.count)
        return (state.escapesHTML ? .safe(text) : .string(text), signal)
    }
}
