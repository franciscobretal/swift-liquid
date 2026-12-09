extension Renderer {
    /// `{{ value | filters }}` and `{% echo value | filters %}`.
    func renderOutput(_ tag: Node) throws {
        guard case .output(let node) = tag else {
            guard case .echo(let node) = tag else {
                return
            }
            return try renderOutput(node)
        }
        try renderOutput(node)
    }

    @inline(never)
    private func renderOutput(_ node: OutputNode) throws {
        try enter(node.sourceOffset)
        try writeValue(try evaluate(node.value))
    }
}
