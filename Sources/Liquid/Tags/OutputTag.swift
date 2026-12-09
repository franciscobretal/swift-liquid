extension Renderer {
    /// `{{ value | filters }}` and `{% echo value | filters %}`.
    @inline(never)
    func renderOutput(_ node: OutputNode) throws {
        try enter(node.sourceOffset)
        try writeValue(try evaluate(node.value))
    }
}
