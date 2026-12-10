extension Renderer {
    /// `{% increment name %}` writes the counter, then adds one; `{% decrement name %}` subtracts one, then writes
    /// it. A counter starts at 0, or at the global of the same name when that is an integer, as in Shopify, where
    /// counters live beside the globals. Assigned variables of the same name are separate.
    mutating func renderCounter(_ node: CounterNode, increments: Bool) throws {
        try enter(node.sourceOffset)
        try chargeName(node.name, times: Self.counterNameUses)
        let current = state.counters[ByteKey(text: node.name)] ?? initialCounter(node.name)
        let (next, overflow) =
            increments ? current.addingReportingOverflow(1) : current.subtractingReportingOverflow(1)
        guard !overflow else {
            throw failure(.render, "The counter '\(node.name)' overflows")
        }
        state.counters[ByteKey(text: node.name)] = next
        try write(String(increments ? current : next))
    }

    /// How many times a counter's name is hashed: to read the counter, to read the global it may start from, and to
    /// store the counter.
    static let counterNameUses = 3

    private mutating func initialCounter(_ name: String) -> Int {
        guard case .int(let value)? = global(Name(name)) else {
            return 0
        }
        return value
    }
}
