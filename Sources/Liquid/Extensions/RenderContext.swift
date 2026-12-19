/// The render a custom node is part of: what a ``LiquidNode`` reads, writes and renders through.
///
/// The renderer hands one to ``LiquidNode/render(into:)``. Every operation is counted against the render's
/// ``LiquidLimits`` as the standard tags' work is: each one scores at least a point of
/// ``LiquidLimits/maxRenderScore``, written text counts against ``LiquidLimits/maxOutputBytes``, assignments against
/// ``LiquidLimits/maxAssignBytes``, bodies against the nesting limit, and the deadline is checked as the score grows.
/// A node therefore cannot do more work through its context than the template it is in could do on its own.
///
/// ```swift
/// func render(into context: inout RenderContext) throws {
///     let heading = try context.evaluate(title)
///     try context.write(.safe("<h2>"))
///     try context.write(heading)
///     try context.write(.safe("</h2>"))
///     try context.render(body, with: ["heading": heading])
/// }
/// ```
///
/// A context cannot be copied or kept: it exists only while the node renders. The first error one of its operations
/// throws fails the render, even if the node catches it, because the render cannot safely go on after it. Let the
/// errors propagate: after the first, every operation throws it again without counting anything, so a loop that
/// catches them and goes on, such as `while true { try? context.render(body) }`, is bounded by nothing.
public struct RenderContext: ~Copyable {
    /// A `{% break %}` or `{% continue %}` that a body reached, or `nil`.
    ///
    /// While it is set, ``render(_:with:)`` and ``capture(_:with:)`` render nothing. When the node returns, an
    /// interrupt still set travels on to the enclosing loop, as it would from a standard block. A node that loops
    /// over its body renders it with ``renderIteration(_:with:)``, which handles it; a node may also set it, to stop
    /// the enclosing loop.
    public var interrupt: LiquidInterrupt?

    /// Where the renderer is while the node renders.
    private let host: RenderHost
    /// The offset of the node's tag, where errors are located.
    private let offset: Int
    /// The first error an operation threw, which fails the render whatever the node does with it.
    private(set) var failure: (any Error)?

    init(host: RenderHost, offset: Int) {
        self.host = host
        self.offset = offset
    }

    /// What filters see of this render: its limits with any per-render overrides, the moment and UTC offset dates
    /// use, the output escaping, and the host's registers.
    public var filterContext: FilterContext {
        host.renderer.state.filterContext
    }

    // MARK: Values

    /// The value of `expression`, with its filters applied.
    ///
    /// It is evaluated as an output's expression is: undefined variables follow the environment's
    /// ``UndefinedMode``, and each filter call is counted and bounded as in the rest of the template.
    ///
    /// - Parameter expression: An expression the tag parsed with its ``TagParser``.
    /// - Returns: The value; for a condition, `true` or `false`.
    /// - Throws: ``LiquidError`` when a limit is reached, a filter fails or, in ``UndefinedMode/strict``, a variable
    ///   is undefined.
    public mutating func evaluate(_ expression: LiquidExpression) throws -> LiquidValue {
        let host = self.host
        return try perform { try host.renderer.evaluateCustom(expression) }
    }

    /// The variable `name` as the template's own scopes hold it: one it assigned or captured, a loop variable, a
    /// counter, or, in a partial that `render` entered, an argument the tag passed. `nil` when none of them holds it,
    /// even when a global of that name exists.
    ///
    /// A partial rendered with `render` sees the globals as well as its arguments, so a read of a name its caller
    /// left out finds the global of the same name. A tag that declares what its partial accepts can tell the two
    /// apart, and assign its own default, or `nil`, to a name the caller left out, which then hides the global for
    /// the rest of the partial.
    ///
    /// It is scored as a read of the variable is, plus a point for the call.
    ///
    /// - Parameter name: The variable's name.
    /// - Returns: The value, or `nil` when only a global, or nothing, holds the name.
    /// - Throws: ``LiquidError`` when a limit is reached.
    public mutating func scopedVariable(named name: String) throws -> LiquidValue? {
        let host = self.host
        return try perform { try host.renderer.scopedVariableCustom(named: name) }
    }

    /// Sets the variable `name` in the template's outermost scope, as `{% assign %}` does, so that the rest of the
    /// template reads it.
    ///
    /// - Parameters:
    ///   - value: The value.
    ///   - name: The variable's name.
    /// - Throws: ``LiquidError`` of kind ``LimitKind/assignBytes`` when the render has assigned too much.
    public mutating func assign(_ value: LiquidValue, to name: String) throws {
        let host = self.host
        try perform { try host.renderer.assignCustom(value, to: name) }
    }

    /// The host's value for `key`, from ``RenderOptions/registers`` or set by a tag earlier in the render.
    ///
    /// Registers hold what tags share during one render, such as a counter or a service the host passes in. A
    /// partial rendered with `render` reads its caller's registers, and what it sets stays inside it.
    public subscript(register key: String) -> (any Sendable)? {
        get { host.renderer.state.registers.custom[key] }
        set {
            // Through a local, as every write to the renderer here: Swift 6.0 to 6.4 emit invalid code under the
            // thread sanitizer for a write through a stored reference of a noncopyable value.
            let host = self.host
            host.renderer.state.registers.custom[key] = newValue
        }
    }

    // MARK: Output

    /// Writes `value` as `{{ value }}` writes it, escaped as the environment's ``OutputEscaping`` asks unless it is
    /// ``LiquidValue/safe(_:)``.
    ///
    /// - Parameter value: The value; pass ``LiquidValue/safe(_:)`` for HTML that must be written as it is.
    /// - Throws: ``LiquidError`` when the output, or the text a `capture` collects, grows past its limit.
    public mutating func write(_ value: LiquidValue) throws {
        let host = self.host
        try perform { try host.renderer.writeCustom(value) }
    }

    // MARK: Bodies

    /// Renders `body` where the node is, with `variables` set in a scope of their own for the body only.
    ///
    /// Each call scores a point, even while ``interrupt`` is set, and nests one level deeper, so a node that renders
    /// bodies in a loop, or nests in itself, stays within the render's limits. Nothing is rendered while
    /// ``interrupt`` is set; a `{% break %}` or `{% continue %}` the body reaches sets it. A node that loops over a
    /// body should call ``renderIteration(_:with:)`` instead, which handles both.
    ///
    /// - Parameters:
    ///   - body: A body from the tag's ``TagParser``.
    ///   - variables: Variables the body reads, such as a loop's element, which hide any of the same name.
    /// - Throws: ``LiquidError`` from the body, or when a limit is reached.
    public mutating func render(_ body: LiquidBody, with variables: [String: LiquidValue] = [:]) throws {
        try chargeCall()
        guard interrupt == nil else {
            return
        }
        // Not through `perform`: this call stays on the stack while the body renders, so it keeps its frame small.
        let host = self.host
        do {
            interrupt = LiquidInterrupt(try host.renderer.renderCustomBody(body, with: variables, at: offset))
        } catch {
            failure = error
            throw error
        }
    }

    /// Renders `body` as ``render(_:with:)`` does, but returns the text instead of writing it, as
    /// `{% capture %}` does.
    ///
    /// The text counts against ``LiquidLimits/maxAssignBytes``. Under ``OutputEscaping/html`` the values in it were
    /// escaped as they were written, so it comes back as ``LiquidValue/safe(_:)``, which is not escaped again. Text
    /// of your own that you add to it must be escaped, or it is written unescaped too.
    ///
    /// - Parameters:
    ///   - body: A body from the tag's ``TagParser``.
    ///   - variables: Variables the body reads.
    /// - Returns: The rendered text, empty while ``interrupt`` is set.
    /// - Throws: ``LiquidError`` from the body, or when a limit is reached.
    public mutating func capture(_ body: LiquidBody, with variables: [String: LiquidValue] = [:]) throws
        -> LiquidValue
    {
        try chargeCall()
        guard interrupt == nil else {
            return .string("")
        }
        let host = self.host
        do {
            let (text, signal) = try host.renderer.captureCustomBody(body, with: variables, at: offset)
            interrupt = LiquidInterrupt(signal)
            return text
        } catch {
            failure = error
            throw error
        }
    }

    /// Renders `body` as one iteration of a loop the node runs, as `for` renders its body, and says whether the loop
    /// goes on.
    ///
    /// It counts the iteration against ``LiquidLimits/maxLoopIterations``, then renders the body. A `{% continue %}`
    /// in the body ends this iteration only; a `{% break %}` ends the loop. Both are consumed here, so they do not
    /// reach a loop around the node:
    ///
    /// ```swift
    /// for index in 1...count {
    ///     guard try context.renderIteration(body, with: ["index": .int(index)]) else { break }
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - body: A body from the tag's ``TagParser``.
    ///   - variables: Variables the body reads, such as the loop's element.
    /// - Returns: `false` when the loop must stop: the body reached `{% break %}`, or ``interrupt`` was already set
    ///   when it was called, by a body rendered outside the loop, which is then left for the enclosing loop.
    /// - Throws: ``LiquidError`` from the body, or when a limit is reached.
    public mutating func renderIteration(_ body: LiquidBody, with variables: [String: LiquidValue] = [:]) throws
        -> Bool
    {
        try countIteration()
        guard interrupt == nil else {
            return false
        }
        try render(body, with: variables)
        let interrupted = interrupt
        interrupt = nil
        return interrupted != .break
    }

    // MARK: Partials

    /// Renders the partial `name` where the node is, as `{% render %}` renders one: in a scope of its own that holds
    /// only `variables` and the globals.
    ///
    /// ```swift
    /// try context.renderPartial(named: "product-card", with: ["product": product, "size": .int(2)])
    /// ```
    ///
    /// The partial comes from the environment's ``PartialSource``, asked once per name in each render, as for
    /// `render`. It is isolated as a `render` partial is: what it assigns and counts stays inside it, it reads the
    /// node's registers but what it sets in them stays inside it too, a `{% break %}` or `{% continue %}` in it ends
    /// only the partial, and `include` cannot be used in it. It is counted as `render` counts one: against
    /// ``LiquidLimits/maxPartialDepth``, the nesting limit and the render score, and what it writes against
    /// ``LiquidLimits/maxOutputBytes``. Errors in the partial are located in the partial; a partial that cannot be
    /// found, or a limit reached in entering it, fails at the node's tag.
    ///
    /// Each call scores a point even while ``interrupt`` is set, and renders nothing then. Tell analysis about the
    /// partial with ``NodeAnalysis/renderPartial(named:arguments:variables:)``.
    ///
    /// - Parameters:
    ///   - name: The partial's name, as the ``PartialSource`` knows it.
    ///   - variables: The variables the partial reads, besides the globals.
    /// - Throws: ``LiquidError`` when the partial cannot be found or parsed, fails, or reaches a limit.
    public mutating func renderPartial(named name: String, with variables: [String: LiquidValue] = [:]) throws {
        try chargeCall()
        guard interrupt == nil else {
            return
        }
        let host = self.host
        let offset = self.offset
        do {
            try host.renderer.renderCustomPartial(named: name, with: variables, at: offset)
        } catch {
            failure = error
            throw error
        }
    }

    // MARK: Limits

    /// Counts one iteration of a loop the node runs against ``LiquidLimits/maxLoopIterations``, which bounds the
    /// iterations of every loop in the render together. Call it once per iteration in a node that loops.
    ///
    /// - Throws: ``LiquidError`` of kind ``LimitKind/loopIterations`` past the limit.
    public mutating func countIteration() throws {
        let host = self.host
        try perform { try host.renderer.countIteration() }
    }

    /// Throws the first error, and otherwise scores the point every body rendered or captured costs, which checks the
    /// deadline, so a node that loops over bodies is stopped even when it renders none.
    private mutating func chargeCall() throws {
        try throwIfFailed()
        let host = self.host
        do {
            try host.renderer.countNode()
        } catch {
            failure = error
            throw error
        }
    }

    /// Runs `operation`, keeping the first error so that the render fails even if the node catches it.
    private mutating func perform<Result>(_ operation: () throws -> Result) throws -> Result {
        try throwIfFailed()
        do {
            return try operation()
        } catch {
            failure = error
            throw error
        }
    }

    private func throwIfFailed() throws {
        if let failure {
            throw failure
        }
    }
}
