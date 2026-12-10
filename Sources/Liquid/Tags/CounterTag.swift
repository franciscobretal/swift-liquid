extension Renderer {
    /// `{% increment name %}` writes the counter, then adds one; `{% decrement name %}` subtracts one, then writes
    /// it. A counter starts at 0, or at the global of the same name when that is an integer, as in Shopify, where
    /// counters live beside the globals. Assigned variables of the same name are separate.
    func renderCounter(_ node: CounterNode, increments: Bool) throws {
        try enter(node.sourceOffset)
        try chargeName(node.name, times: 3)
        let current = state.counters[node.name] ?? initialCounter(node.name)
        let (next, overflow) =
            increments ? current.addingReportingOverflow(1) : current.subtractingReportingOverflow(1)
        guard !overflow else {
            throw failure(.render, "The counter '\(node.name)' overflows")
        }
        state.counters[node.name] = next
        try write(String(increments ? current : next))
    }

    private func initialCounter(_ name: String) -> Int {
        guard case .int(let value)? = globals[name] else {
            return 0
        }
        return value
    }
}
