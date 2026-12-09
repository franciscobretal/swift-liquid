extension LaxParser {
    /// Shopify's lax `cycle`: `\A(QuotedFragment)\s*:\s*(.*)` for a named cycle, else `\A QuotedFragment+`. The
    /// values are the first quoted fragment of each comma-separated piece, commas inside quotes included.
    func cycle() throws -> (group: Expression?, values: [Expression]) {
        let start = scanner.skipWhitespace(from: markup.lowerBound, to: markup.upperBound)
        guard let fragmentEnd = scanner.fragmentEnd(at: start, end: markup.upperBound) else {
            throw syntaxError("Syntax Error in 'cycle' - Valid syntax: cycle [name :] var [, var2, var3 ...]")
        }
        guard let group = cycleGroup(start..<fragmentEnd) else {
            return (nil, try cycleValues(start..<markup.upperBound))
        }
        let valuesStart = scanner.skipWhitespace(from: group.colon + 1, to: markup.upperBound)
        return (try expression(group.name, depth: 0), try cycleValues(valuesStart..<markup.upperBound))
    }

    /// The group name of `name: values`: the longest prefix of the first fragment that a `:` follows, after
    /// optional whitespace, as Shopify's backtracking regex finds it.
    private func cycleGroup(_ fragment: Range<Int>) -> (name: Range<Int>, colon: Int)? {
        let colon = scanner.skipWhitespace(from: fragment.upperBound, to: markup.upperBound)
        if colon < markup.upperBound && source[colon] == ASCII.colon {
            return (fragment, colon)
        }
        guard let inner = unquotedColons(in: fragment).last(where: { $0 > fragment.lowerBound }) else {
            return nil
        }
        return (fragment.lowerBound..<inner, inner)
    }

    private func unquotedColons(in range: Range<Int>) -> [Int] {
        var colons: [Int] = []
        var index = range.lowerBound
        while index < range.upperBound {
            if ASCII.isQuote(source[index]), let end = scanner.quotedEnd(at: index, end: range.upperBound) {
                index = end
                continue
            }
            if source[index] == ASCII.colon {
                colons.append(index)
            }
            index += 1
        }
        return colons
    }

    private func cycleValues(_ range: Range<Int>) throws -> [Expression] {
        let pieces = source[range].indices.filter { source[$0] == ASCII.comma }
        let bounds = [range.lowerBound] + pieces.map { $0 + 1 }
        let ends = pieces + [range.upperBound]
        return try zip(bounds, ends).compactMap { start, end in
            try scanner.findFragment(in: start..<end).map { try expression($0, depth: 0) }
        }
    }
}
