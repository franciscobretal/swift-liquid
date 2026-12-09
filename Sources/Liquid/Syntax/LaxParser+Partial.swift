extension LaxParser {
    /// Shopify's lax `render`: `(QuotedString+|VariableSegment+)(\s+(with|for)\s+(QuotedFragment+))?` then
    /// `(\s+as\s+(VariableSegment+))?`, matched at the leftmost place it can start, and the `TagAttributes` scan.
    func render() throws -> PartialNode {
        guard let name = leftmostRenderName() else {
            throw syntaxError("Syntax error in tag 'render' - Template name must be a quoted string")
        }
        guard case .literal(.string(let literal)) = try expression(name, depth: 0) else {
            throw syntaxError("Syntax error in tag 'render' - Template name must be a quoted string")
        }
        return try partial(name: .literal(literal), after: name.upperBound)
    }

    /// Shopify's lax `include`: `(QuotedFragment+)(\s+(?:with|for)\s+(QuotedFragment+))?` then
    /// `(\s+as\s+(VariableSegment+))?`, and the `TagAttributes` scan.
    func include() throws -> PartialNode {
        guard let first = scanner.findFragment(in: markup),
            let end = scanner.fragmentsEnd(at: first.lowerBound, end: markup.upperBound)
        else {
            throw syntaxError(
                "Error in tag 'include' - Valid syntax: include '[template]' (with|for) [object|collection]")
        }
        let name = try expression(first.lowerBound..<end, depth: 0)
        guard case .literal(.string(let literal)) = name else {
            return try partial(name: .dynamic(name), after: end)
        }
        return try partial(name: .literal(literal), after: end)
    }

    private func partial(name: PartialName, after nameEnd: Int) throws -> PartialNode {
        let binding = try partialBinding(after: nameEnd)
        let alias = partialAlias(after: binding?.end ?? nameEnd)
        let arguments = try tagAttributes().map { attribute in
            KeywordArgument(name: context.text(attribute.key), value: try expression(attribute.value, depth: 0))
        }
        return PartialNode(
            name: name, binding: binding?.binding, alias: alias.map(context.text), arguments: arguments,
            sourceOffset: tagOffset)
    }

    private func partialBinding(after index: Int) throws -> (binding: PartialBinding, end: Int)? {
        let isWith = spacedWordEnd(Keyword.with, at: index) != nil
        guard let valueStart = spacedWordEnd(Keyword.with, at: index) ?? spacedWordEnd(Keyword.forKeyword, at: index),
            let valueEnd = scanner.fragmentsEnd(at: valueStart, end: markup.upperBound)
        else {
            return nil
        }
        let value = try expression(valueStart..<valueEnd, depth: 0)
        return (isWith ? .with(value) : .for(value), valueEnd)
    }

    private func partialAlias(after index: Int) -> Range<Int>? {
        guard let start = spacedWordEnd(Keyword.asKeyword, at: index) else {
            return nil
        }
        let end = scanner.wordEnd(from: start, to: markup.upperBound, allowingDash: true)
        return end > start ? start..<end : nil
    }

    /// The first run of quoted strings or of `[\w-]` bytes in the markup.
    private func leftmostRenderName() -> Range<Int>? {
        var index = markup.lowerBound
        while index < markup.upperBound {
            if let end = renderNameEnd(at: index) {
                return index..<end
            }
            index += 1
        }
        return nil
    }

    private func renderNameEnd(at start: Int) -> Int? {
        guard ASCII.isQuote(source[start]) else {
            let end = scanner.wordEnd(from: start, to: markup.upperBound, allowingDash: true)
            return end > start ? end : nil
        }
        guard var end = scanner.quotedEnd(at: start, end: markup.upperBound) else {
            return nil
        }
        while end < markup.upperBound && ASCII.isQuote(source[end]),
            let next = scanner.quotedEnd(at: end, end: markup.upperBound)
        {
            end = next
        }
        return end
    }
}
