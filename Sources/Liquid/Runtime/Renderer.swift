/// Renders a template's syntax tree, once: a renderer is created per render and never shared. It is a class so that
/// the many functions of one render share it by reference. It renders into an ``OutputBuffer``: a tree-walking
/// interpreter whose recursion is bounded by the nesting of the template and its partials, and whose work is counted
/// against the limits as it goes.
///
/// Each standard tag's rendering lives next to its parsing, in `Tags/`. A tag's work before and after its body runs
/// in helpers marked `@inline(never)`, so that their locals stay out of the frames that remain on the stack while
/// the body renders: those frames are what bounds the nesting a thread's stack can hold.
final class Renderer {
    /// The deepest nesting of block bodies one render enters, across partials. A single template never reaches it,
    /// since ``LiquidLimits/maxSafeParseDepth`` bounds its own nesting; it stops a chain of partials, each nested
    /// deeply, from exhausting the stack of the thread that renders.
    static let maxNesting = LiquidLimits.maxSafeParseDepth + 32
    /// The levels of ``maxNesting`` a partial takes: entering one takes about as much stack as three blocks.
    static let partialNesting = 3
    /// The levels of ``maxNesting`` a custom block's body takes: its own, and one for the host's frames below it.
    static let customBodyNesting = 2

    let environment: Environment
    let globals: [String: LiquidValue]
    var state: RenderState
    var output: OutputBuffer
    /// The buffers set aside while a body renders into another, innermost last.
    private var setAside: [OutputBuffer] = []
    /// The globals by their bytes, built the first time a name that is not ASCII is looked up.
    private lazy var globalsByBytes: [ByteKey: LiquidValue] = Dictionary(
        globals.map { (ByteKey(text: $0.key), $0.value) }, uniquingKeysWith: { first, _ in first })

    /// The global named `name`, matched by its bytes. An ASCII name is looked up as it is, since `String` hashes and
    /// compares ASCII byte for byte; any other name in a table keyed by bytes, so a name the data spells with a long
    /// run of combining marks is hashed in one pass rather than normalised first.
    func global(_ name: Name) -> LiquidValue? {
        name.isASCII ? globals[name.text] : globalsByBytes[ByteKey(text: name.text)]
    }

    private init(environment: Environment, globals: [String: LiquidValue], state: RenderState) {
        self.environment = environment
        self.globals = globals
        self.state = state
        output = OutputBuffer()
    }

    /// Renders `template` into `buffer`.
    static func render(
        _ template: Template, globals: [String: LiquidValue], options: RenderOptions, into buffer: inout OutputBuffer
    ) throws {
        let limits = options.limits ?? template.environment.limits
        let offsets = -RenderOptions.maxUTCOffset...RenderOptions.maxUTCOffset
        guard offsets.contains(options.utcOffset) else {
            throw LiquidError(
                kind: .argument,
                message: "The UTC offset \(options.utcOffset) is beyond ±\(RenderOptions.maxUTCOffset) seconds",
                location: nil)
        }
        let context = FilterContext(
            limits: limits, now: options.now ?? WallClock.now(), utcOffset: options.utcOffset,
            outputEscaping: template.environment.outputEscaping, registers: options.registers)
        let deadline = effectiveDeadline(options.deadline, maxDuration: limits.maxRenderDuration)
        let renderer = Renderer(
            environment: template.environment, globals: globals,
            state: RenderState(
                template: template, limits: limits, deadline: deadline.map(Deadline.init), filterContext: context))
        swap(&renderer.output, &buffer)
        defer {
            renderer.output = renderer.setAside.first ?? renderer.output
            swap(&renderer.output, &buffer)
        }
        let (end, overflow) = renderer.output.byteCount.addingReportingOverflow(max(0, limits.maxOutputBytes))
        renderer.output.limit = overflow ? Int.max : end
        defer { renderer.output.limit = Int.max }
        _ = try renderer.renderBlock(template.nodes)
    }

    /// The earlier of the host's deadline and the end of the longest render the limits allow.
    private static func effectiveDeadline(_ deadline: ContinuousClock.Instant?, maxDuration: Duration?)
        -> ContinuousClock.Instant?
    {
        guard let maxDuration else {
            return deadline
        }
        // A duration this long never ends a render, and clamping it keeps the addition from overflowing.
        let clamped = min(maxDuration, .seconds(Int64(1) << 40))
        let end = ContinuousClock.now + clamped
        return deadline.map { min($0, end) } ?? end
    }

    // MARK: Nodes

    /// Renders a block body, stopping at the first `break` or `continue`, which it returns.
    func renderBlock(_ nodes: [Node]) throws -> RenderSignal {
        try openNesting(1)
        var index = 0
        var signal = RenderSignal.normal
        while index < nodes.count, case .normal = signal {
            signal = try render(nodes[index])
            index += 1
        }
        state.nesting -= 1
        return signal
    }

    /// Counts `levels` of nesting opening, failing past ``maxNesting``. Its matching close is not deferred: a
    /// failure ends the render, so the count no longer matters then.
    func openNesting(_ levels: Int) throws {
        guard state.nesting + levels <= Self.maxNesting else {
            throw nestingFailure()
        }
        state.nesting += levels
    }

    @inline(never)
    private func nestingFailure() -> LiquidError {
        failure(
            .limitExceeded(.partialDepth),
            "Nesting too deep: partials and their blocks nest more than \(Self.maxNesting) levels")
    }

    /// Renders one node. It binds no payload itself: in a debug build every binding of a switch takes its own stack
    /// slot, and this frame stays on the stack while a block's body renders, so it dispatches to a helper per kind
    /// of node and binds the payload there, where only that kind's frames are on the stack. Each helper's `default`
    /// is never reached, and throws ``misdispatched(_:)`` rather than skip the node.
    private func render(_ node: Node) throws -> RenderSignal {
        switch node {
        case .if, .unless: return try renderConditionalNode(node)
        case .for: return try renderForNode(node)
        case .case: return try renderCaseNode(node)
        case .tablerow: return try renderTablerowNode(node)
        case .capture: return try renderCaptureNode(node)
        case .liquid, .ifchanged: return try renderInlineBody(node)
        case .include, .render: return try renderPartialNode(node)
        case .custom: return try renderCustomNode(node)
        default: return try renderLeaf(node)
        }
    }

    @inline(never)
    private func renderConditionalNode(_ node: Node) throws -> RenderSignal {
        switch node {
        case .if(let conditional): return try renderConditional(conditional, negatingFirst: false)
        case .unless(let conditional): return try renderConditional(conditional, negatingFirst: true)
        default: throw misdispatched(node)
        }
    }

    @inline(never)
    private func renderForNode(_ node: Node) throws -> RenderSignal {
        guard case .for(let loop) = node else {
            throw misdispatched(node)
        }
        return try renderFor(loop)
    }

    @inline(never)
    private func renderCaseNode(_ node: Node) throws -> RenderSignal {
        guard case .case(let caseNode) = node else {
            throw misdispatched(node)
        }
        return try renderCase(caseNode)
    }

    @inline(never)
    private func renderTablerowNode(_ node: Node) throws -> RenderSignal {
        guard case .tablerow(let tablerow) = node else {
            throw misdispatched(node)
        }
        try renderTablerow(tablerow)
        return .normal
    }

    @inline(never)
    private func renderCaptureNode(_ node: Node) throws -> RenderSignal {
        guard case .capture(let capture) = node else {
            throw misdispatched(node)
        }
        return try renderCapture(capture)
    }

    @inline(never)
    private func renderInlineBody(_ node: Node) throws -> RenderSignal {
        switch node {
        case .liquid(let body, let offset): return try renderLiquid(body, at: offset)
        case .ifchanged(let body, let offset): return try renderIfchanged(body, at: offset)
        default: throw misdispatched(node)
        }
    }

    @inline(never)
    private func renderPartialNode(_ node: Node) throws -> RenderSignal {
        switch node {
        case .include(let include): return try renderInclude(include)
        case .render(let partial): try renderPartial(partial)
        default: throw misdispatched(node)
        }
        return .normal
    }

    @inline(never)
    private func renderCustomNode(_ node: Node) throws -> RenderSignal {
        guard case .custom(let custom) = node else {
            throw misdispatched(node)
        }
        return try renderCustom(custom)
    }

    /// The error of a node handed to a helper for another kind, which ``render(_:)`` never does: a render error
    /// rather than a node silently skipped.
    @inline(never)
    private func misdispatched(_ node: Node) -> LiquidError {
        failure(.render, "Internal error: a node was rendered as one of another kind")
    }

    /// The nodes that render no body.
    @inline(never)
    private func renderLeaf(_ node: Node) throws -> RenderSignal {
        switch node {
        case .text(let text, let offset), .raw(let text, let offset): try renderText(text, at: offset)
        case .output(let output), .echo(let output): try renderOutput(output)
        case .break(let offset): return try renderInterrupt(.break, at: offset)
        case .continue(let offset): return try renderInterrupt(.continue, at: offset)
        case .increment(let counter): try renderCounter(counter, increments: true)
        case .decrement(let counter): try renderCounter(counter, increments: false)
        case .assign(let assign): try renderAssign(assign)
        case .cycle(let cycle): try renderCycle(cycle)
        default: break
        }
        return .normal
    }

    @inline(never)
    private func renderText(_ text: String, at offset: Int) throws {
        try enter(offset)
        try write(text)
    }

    /// `{% break %}` and `{% continue %}`, returned to the innermost loop.
    @inline(never)
    private func renderInterrupt(_ signal: RenderSignal, at offset: Int) throws -> RenderSignal {
        try enter(offset)
        return signal
    }

    private func renderLiquid(_ body: [Node], at offset: Int) throws -> RenderSignal {
        try enter(offset)
        return try renderBlock(body)
    }

    // MARK: Counting

    /// Records that the tag at `offset` is rendering, and counts it.
    @inline(never)
    func enter(_ offset: Int) throws {
        state.offset = offset
        try countNode()
    }

    /// Counts one point of render score.
    func countNode() throws {
        try charge(1)
    }

    /// Counts `points` of render score, for work that costs more than one node, such as a long string searched.
    /// The deadline is checked whenever the score crosses a multiple of ``RenderState/deadlineCheckInterval``.
    func charge(_ points: Int) throws {
        guard points <= state.remainingScore else {
            throw failure(
                .limitExceeded(.renderScore), "The render score exceeds the limit of \(state.limits.maxRenderScore)")
        }
        let before = state.renderScore
        state.renderScore += points
        guard before / RenderState.deadlineCheckInterval != state.renderScore / RenderState.deadlineCheckInterval
        else {
            return
        }
        try checkDeadline()
    }

    /// Charges the work a call that spends a budget did: the budget it was given was the remaining score, so one it
    /// overspent, which it leaves negative, breaches the limit.
    func charge(spending budget: Int, from start: Int) throws {
        try charge(budget < 0 ? start + 1 : start - budget)
    }

    /// Counts one loop iteration, which also scores one point, and checks the deadline every
    /// ``iterationsPerDeadlineCheck`` iterations, so that a render of cheap iterations stops soon after its time runs
    /// out.
    @inline(never)
    func countIteration() throws {
        guard state.loopIterations < state.limits.maxLoopIterations else {
            throw failure(
                .limitExceeded(.loopIterations),
                "Loops ran more than the limit of \(state.limits.maxLoopIterations) iterations")
        }
        state.loopIterations += 1
        try countNode()
        if state.loopIterations % Self.iterationsPerDeadlineCheck == 0 {
            try checkDeadline()
        }
    }

    /// How many loop iterations pass between readings of the clock: an iteration whose body is slow scores, and the
    /// score reads the clock every ``RenderState/deadlineCheckInterval`` points, so this only bounds how long cheap
    /// iterations run past the deadline, to well under a millisecond, while sparing them a clock reading each.
    static let iterationsPerDeadlineCheck = 64

    /// Throws when the render is past its deadline. Called as the score grows, and before work whose cost is not
    /// scored as it happens: a loop starting, a partial loaded.
    func checkDeadline() throws {
        guard let deadline = state.deadline, deadline.hasPassed() else {
            return
        }
        throw failure(.limitExceeded(.deadline), "The render ran past its deadline")
    }

    // MARK: Output

    /// Writes literal text.
    func write(_ text: String) throws {
        try write(text, escaping: false)
    }

    /// Writes a value as `{{ }}` writes it, escaped as the environment asks unless it is ``LiquidValue/safe(_:)``.
    /// Arrays and objects are written element by element, each counted, so a value too large to write fails at the
    /// output limit, the render score or the deadline instead of being built in full.
    func writeValue(_ value: LiquidValue) throws {
        if let piece = value.outputPiece {
            if case .double = value.resolvedForOutput {
                try charge(RubyFloat.writingPoints)
            }
            try write(piece.text, escaping: state.escapesHTML && !piece.isSafe)
            return
        }
        do {
            var inspected = 0
            try value.forEachOutputPiece(visit: countNode) { text, isSafe in
                inspected += text.utf8.count
                try write(text, escaping: state.escapesHTML && !isSafe)
            }
            try charge(LiquidValue.inspectionCost(inspected))
        } catch let failure as ValueTraversalFailure {
            throw self.failure(.render, failure.message)
        }
    }

    private func write(_ text: String, escaping: Bool) throws {
        try charge(LiquidValue.textCost(text.utf8.count))
        guard escaping ? output.appendEscapingHTML(text) : output.append(text) else {
            throw outputLimitFailure()
        }
    }

    private func outputLimitFailure() -> LiquidError {
        guard output.limitKind == .assignBytes else {
            return failure(
                .limitExceeded(.outputBytes), "The output exceeds the limit of \(state.limits.maxOutputBytes) bytes")
        }
        return assignmentFailure()
    }

    /// Sends what is written next to `buffer`, until ``endAside()``: for a body whose text is assigned or compared
    /// before it is written, such as `capture`'s.
    @inline(never)
    func beginAside(_ buffer: OutputBuffer) {
        setAside.append(output)
        output = buffer
    }

    /// Returns what was written since ``beginAside(_:)``, and goes back to writing where it wrote before.
    @inline(never)
    func endAside() -> String {
        let text = output.text
        output = setAside.popLast() ?? OutputBuffer()
        return text
    }

    // MARK: Assignments

    /// Counts `bytes` assigned by `assign` or `capture` against ``LiquidLimits/maxAssignBytes``, which bounds what one
    /// render assigns in all, as Shopify's assign score does.
    func chargeAssignment(_ bytes: Int) throws {
        guard bytes <= state.remainingAssignBytes else {
            throw assignmentFailure()
        }
        state.assignedBytes += bytes
    }

    private func assignmentFailure() -> LiquidError {
        failure(
            .limitExceeded(.assignBytes),
            "Assignments in this render exceed the limit of \(state.limits.maxAssignBytes) bytes")
    }

    // MARK: Errors

    /// An error at the tag or output reached, or at `offset` when given, in the template rendering.
    @inline(never)
    func failure(_ kind: LiquidError.Kind, _ message: String, at offset: Int? = nil) -> LiquidError {
        LiquidError(kind: kind, message: message, location: state.template.location(at: offset ?? state.offset))
    }

    /// `error`, thrown by host code such as a filter or a partial source, as a ``LiquidError`` located at `offset`.
    /// A ``LiquidError`` keeps its kind, message and any location it already has; another error becomes a
    /// ``LiquidError/Kind/render`` error with its description.
    @inline(never)
    func located(_ error: any Error, at offset: Int) -> LiquidError {
        guard let liquidError = error as? LiquidError else {
            return failure(.render, String(describing: error), at: offset)
        }
        guard liquidError.location == nil else {
            return liquidError
        }
        return failure(liquidError.kind, liquidError.message, at: offset)
    }
}
