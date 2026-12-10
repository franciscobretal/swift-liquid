/// The work one filter call does reading values, in bytes.
///
/// Two kinds of reading are counted, and both are reported to the renderer, which charges them to the render's score
/// at its rate for text (``LiquidValue/textCost(_:)``), so a template that calls a filter many times pays for what each
/// call reads:
///
/// - Reading the input and the arguments as text is recorded as it happens, with no limit of its own: the values
///   were within the limits when they were built.
/// - Work done per element, in comparing, hashing or searching, is also limited to ``LiquidLimits/maxAssignBytes``
///   per call. An array can hold many references to one large value at no cost to the limit, so a filter that reads
///   10,000 references to a 1 MiB string reads 10 GiB, and fails instead.
final class WorkBudget {
    private let name: String
    private let limit: Int
    private var remaining: Int
    private let allowance: ScoreAllowance
    /// The bytes read so far, of both kinds, and the drop reads, each counted as ``LiquidValue/textBytesPerPoint``.
    private(set) var spent = 0

    init(name: String, limit: Int, allowance: ScoreAllowance = ScoreAllowance()) {
        self.name = name
        self.limit = limit
        self.remaining = limit
        self.allowance = allowance
    }

    /// Records that the call asks a drop for a value, at a point of render score, as the renderer charges a drop read
    /// in a template: see ``step(reading:)``.
    func readDrop() throws {
        try step(reading: LiquidValue.textBytesPerPoint)
    }

    /// Records `bytes` of work done on one element, a key looked up, a value compared or a drop read, and throws as
    /// soon as the call has spent more than the render's score has left, or when the render's deadline has passed,
    /// which it checks each time the work crosses ``RenderState/deadlineCheckInterval`` points. A filter over many
    /// elements is so stopped while it reads them, not only once it returns. The renderer charges the points when
    /// the call returns or throws, and fails the render with its own error.
    func step(reading bytes: Int) throws {
        let before = LiquidValue.textCost(spent)
        record(bytes)
        let after = LiquidValue.textCost(spent)
        guard after <= allowance.remainingScore else {
            throw LiquidError(
                kind: .limitExceeded(.renderScore), message: "'\(name)' read past the render score", location: nil)
        }
        try checkDeadline(before: before, after: after)
    }

    /// Throws when the render is past its deadline, for a loop whose steps are not scored as they happen.
    func checkDeadline() throws {
        try checkDeadline(before: 0, after: RenderState.deadlineCheckInterval)
    }

    /// Throws when the render is past its deadline, reading the clock only when the points spent, from `before` to
    /// `after`, cross a multiple of ``RenderState/deadlineCheckInterval``.
    private func checkDeadline(before: Int, after: Int) throws {
        guard before / RenderState.deadlineCheckInterval != after / RenderState.deadlineCheckInterval,
            let deadline = allowance.deadline, ContinuousClock.now >= deadline
        else {
            return
        }
        throw LiquidError(kind: .limitExceeded(.deadline), message: "The render ran past its deadline", location: nil)
    }

    /// Records `bytes` read as text, without a limit of their own.
    func record(_ bytes: Int) {
        spent = spent.addingReportingOverflow(bytes).overflow ? Int.max : spent + bytes
    }

    /// Charges `bytes` of per-element work, throwing the limit error when the budget is spent.
    func charge(_ bytes: Int) throws {
        guard bytes <= remaining else {
            record(remaining)
            remaining = 0
            throw Self.exhausted(name, limit: limit)
        }
        remaining -= bytes
        let before = LiquidValue.textCost(spent)
        record(bytes)
        try checkDeadline(before: before, after: LiquidValue.textCost(spent))
    }

    /// The error of a call whose per-element work passed ``LiquidLimits/maxAssignBytes``.
    static func exhausted(_ filter: String, limit: Int) -> LiquidError {
        LiquidError(
            kind: .limitExceeded(.assignBytes),
            message: "'\(filter)' read more than the limit of \(limit) bytes from its values", location: nil)
    }

    /// Charges the work of reading all of `value`: the bytes of its strings and keys, and the memory of every value
    /// in it, nested arrays, objects and drops included, as each is put aside to be read.
    ///
    /// The walk is iterative and bounded three ways: by the budget, which every value put aside is charged to before
    /// it is stored; by ``LiquidValue/maxTraversalDepth``, past which it fails as inspection does; and by expanding
    /// each drop once, so a drop that stands for references to itself is read once.
    func charge(reading value: LiquidValue) throws {
        var walk = Walk(budget: self)
        try walk.read(value)
    }

    /// One walk over a value: the values still to read, with their depth, and the drops already expanded.
    private struct Walk {
        let budget: WorkBudget
        var pending: [(value: LiquidValue, depth: Int)] = []
        var expanded = Set<AnyLiquidDrop>()

        mutating func read(_ value: LiquidValue) throws {
            try put(value, depth: 0)
            while let (next, depth) = pending.popLast() {
                switch next {
                case .string(let text), .safe(let text): try budget.charge(text.utf8.count)
                case .array(let elements): try put(elements, depth: depth + 1)
                case .object(let object): try put(object, depth: depth + 1)
                case .drop(let drop): try expand(drop, depth: depth)
                default: continue
                }
            }
        }

        private mutating func put(_ value: LiquidValue, depth: Int) throws {
            guard depth <= LiquidValue.maxTraversalDepth else {
                throw FilterError.render(ValueTraversalFailure.tooDeep.message)
            }
            try budget.charge(MemoryLayout<LiquidValue>.stride)
            pending.append((value, depth))
        }

        private mutating func put(_ elements: [LiquidValue], depth: Int) throws {
            for element in elements {
                try put(element, depth: depth)
            }
        }

        private mutating func put(_ object: LiquidObject, depth: Int) throws {
            for pair in object {
                try budget.charge(pair.key.utf8.count)
                try put(pair.value, depth: depth)
            }
        }

        private mutating func expand(_ drop: AnyLiquidDrop, depth: Int) throws {
            guard expanded.insert(drop).inserted else {
                return
            }
            try budget.readDrop()
            guard let standIn = drop.base.toLiquid() else {
                return
            }
            if case .drop = standIn {
                return
            }
            try put(standIn, depth: depth + 1)
        }
    }
}
