/// One call of a standard filter: its name, its arguments and the render's context, with the size checks every
/// filter that builds a value runs before it allocates.
struct FilterRun {
    /// The filter's name, for error messages.
    let name: String
    /// The positional arguments, followed by the keyword arguments as one object when there are any, as Shopify
    /// passes them.
    let arguments: [LiquidValue]
    /// The render's context.
    let context: FilterContext
    /// The work the call may still do reading the values it compares, hashes or searches.
    let budget: WorkBudget

    init(name: String, arguments: [LiquidValue], context: FilterContext) {
        self.name = name
        self.arguments = arguments
        self.context = context
        self.budget = WorkBudget(name: name, limit: context.limits.maxAssignBytes, allowance: context.allowance)
    }

    /// The largest value the filter may build, in bytes.
    var limit: Int {
        context.limits.maxAssignBytes
    }

    /// Records that the call asks a drop for a value, which runs the host's code, before it asks.
    func readDrop() throws {
        try budget.readDrop()
    }

    /// The argument at `index`, or `nil` when the call has fewer.
    func argument(_ index: Int) -> LiquidValue? {
        index < arguments.count ? arguments[index] : nil
    }

    /// Throws unless a value of `bytes` bytes fits the limit.
    func check(bytes: Int) throws {
        guard bytes <= limit else {
            throw FilterError.assignBytes(name, limit: limit)
        }
    }

    /// Throws unless an array of `count` elements fits the limit, counted as ``LiquidValue/assignCost`` counts it.
    func check(elements count: Int) throws {
        try check(bytes: LiquidValue.assignCost(ofElements: count))
    }

    /// `first + second`, throwing the limit error when the sum does not fit an `Int` or the limit.
    func total(_ first: Int, _ second: Int) throws -> Int {
        let (sum, overflow) = first.addingReportingOverflow(second)
        guard !overflow else {
            throw FilterError.assignBytes(name, limit: limit)
        }
        try check(bytes: sum)
        return sum
    }

    /// Scores work the filter does on `bytes` beyond reading them, at a point per `bytesPerPoint`: case mapping, decoding
    /// or rewriting text costs several times what reading it does.
    func chargeWork(bytes: Int, bytesPerPoint: Int) throws {
        let (scaled, overflow) = (bytes / max(1, bytesPerPoint)).multipliedReportingOverflow(
            by: LiquidValue.textBytesPerPoint)
        try budget.step(reading: overflow ? Int.max : scaled)
    }

    /// A text builder bounded by this call's limit.
    func textBuilder() -> FilterTextBuilder {
        FilterTextBuilder(run: self)
    }

    /// The text of `value`, as Shopify's `Utils.to_s` gives it, built within this call's limit.
    /// Its bytes are recorded as work the call did.
    func text(_ value: LiquidValue) throws -> String {
        let text = try FilterValues.text(value, self)
        // Checked before the filter scans it: a string can be far longer than the score has left to read.
        try budget.step(reading: text.utf8.count)
        return text
    }

    /// The argument at `index` as text, or `fallback` when the call has fewer arguments.
    func text(argument index: Int, default fallback: String = "") throws -> String {
        guard let value = argument(index) else {
            return fallback
        }
        return try text(value)
    }
}
