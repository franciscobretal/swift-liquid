extension Parser {
    /// `assign name = value | filters`, read as Shopify's unanchored `(VariableSignature+)\s*=\s*(.*)`: the name is
    /// the leftmost signature followed by `=`, in every syntax mode.
    func parseAssign(_ head: TagHead) throws -> ParsedNode {
        let source = context.source
        let scanner = LaxScanner(source: source)
        let end = head.markup.upperBound
        let equalsAfter = { (index: Int) in scanner.skipWhitespace(from: index, to: end) }
        let name = VariableSignature(source: source).first(in: head.markup) { index in
            let equals = equalsAfter(index)
            return equals < end && source[equals] == ASCII.equals
        }
        guard let name else {
            throw ParseFailure.syntax(
                "Syntax Error in 'assign' - Valid syntax: assign [var] = [source]", at: head.offset)
        }
        let value = try parseFilteredMarkup((equalsAfter(name.upperBound) + 1)..<end, tagOffset: head.offset)
        let node = AssignNode(name: context.text(name), value: value, sourceOffset: head.offset)
        return ParsedNode(node: .assign(node), isBlank: true)
    }
}

extension Renderer {
    /// `{% assign name = value %}`: sets the variable in the template's outermost scope, after counting the value
    /// against what this render may still assign (``LiquidLimits/maxAssignBytes``).
    mutating func renderAssign(_ node: AssignNode) throws {
        try enter(node.sourceOffset)
        let value = try evaluate(node.value)
        state.offset = node.sourceOffset
        try chargeAssignment(value.assignCost)
        try chargeName(node.name)
        state.frames[0].variables[ByteKey(text: node.name)] = value
    }
}
