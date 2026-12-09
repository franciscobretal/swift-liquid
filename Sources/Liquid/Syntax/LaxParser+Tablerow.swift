extension LaxParser {
    /// Shopify's lax `tablerow`: the leftmost `(\w+)\s+in\s+(QuotedFragment+)`, then the `TagAttributes` scan, which
    /// keeps `cols`, `limit` and `offset` and ignores any other name.
    func tablerowHeader() throws -> TablerowHeader {
        guard let declaration = leftmostTablerowDeclaration() else {
            throw syntaxError(
                "Syntax Error in 'table_row loop' - Valid syntax: table_row [item] in [collection] cols=3")
        }
        var header = TablerowHeader(
            variable: context.text(declaration.variable), collection: try expression(declaration.collection, depth: 0))
        for attribute in tagAttributes() {
            _ = header.set(attribute.key, to: try expression(attribute.value, depth: 0), in: context)
        }
        return header
    }

    private func leftmostTablerowDeclaration() -> (variable: Range<Int>, collection: Range<Int>)? {
        var index = markup.lowerBound
        while index < markup.upperBound {
            let wordEnd = scanner.wordEnd(from: index, to: markup.upperBound)
            guard wordEnd > index else {
                index += 1
                continue
            }
            if let collectionStart = spacedWordEnd(Keyword.inKeyword, at: wordEnd),
                let collectionEnd = scanner.fragmentsEnd(at: collectionStart, end: markup.upperBound)
            {
                return (index..<wordEnd, collectionStart..<collectionEnd)
            }
            index = wordEnd
        }
        return nil
    }
}
