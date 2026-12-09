extension LaxParser {
    // MARK: Conditions

    /// Shopify's lax `if`: operands split at the words `and` and `or`, each `fragment operator fragment`.
    func condition(tagName: String) throws -> Condition {
        let chunks = conditionChunks()
        guard let firstChunk = chunks.first, chunks.allSatisfy({ !$0.range.isEmpty }) else {
            throw syntaxError("Syntax Error in tag '\(tagName)' - Valid syntax: \(tagName) [expression]")
        }
        let first = try comparison(firstChunk.range, tagName: tagName)
        let rest = try chunks.dropFirst().map { chunk in
            ConditionLink(
                logicalOperator: chunk.logicalOperator ?? .and,
                comparison: try comparison(chunk.range, tagName: tagName)
            )
        }
        return Condition(first: first, rest: rest)
    }

    /// The operands between `and`/`or` words, each with the operator before it.
    private func conditionChunks() -> [(logicalOperator: LogicalOperator?, range: Range<Int>)] {
        var chunks: [(logicalOperator: LogicalOperator?, range: Range<Int>)] = []
        var pending: LogicalOperator?
        var group: [Range<Int>] = []
        for item in conditionItems() {
            guard let logicalOperator = logicalOperator(item) else {
                group.append(item)
                continue
            }
            chunks.append((pending, span(group)))
            pending = logicalOperator
            group = []
        }
        chunks.append((pending, span(group)))
        return chunks
    }

    private func span(_ items: [Range<Int>]) -> Range<Int> {
        guard let first = items.first, let last = items.last else {
            return markup.upperBound..<markup.upperBound
        }
        return first.lowerBound..<last.upperBound
    }

    private func logicalOperator(_ item: Range<Int>) -> LogicalOperator? {
        if context.matches(item, Keyword.and) {
            return .and
        }
        return context.matches(item, Keyword.or) ? .or : nil
    }

    /// Whitespace-separated quoted fragments, or runs of other non-whitespace bytes.
    private func conditionItems() -> [Range<Int>] {
        var items: [Range<Int>] = []
        var index = scanner.skipWhitespace(from: markup.lowerBound, to: markup.upperBound)
        while index < markup.upperBound {
            let end = scanner.fragmentEnd(at: index, end: markup.upperBound) ?? nonWhitespaceEnd(from: index)
            items.append(index..<end)
            index = scanner.skipWhitespace(from: end, to: markup.upperBound)
        }
        return items
    }

    private func nonWhitespaceEnd(from start: Int) -> Int {
        source[start..<markup.upperBound].firstIndex(where: ASCII.isWhitespace) ?? markup.upperBound
    }

    /// Shopify's `(QuotedFragment)\s*([=!<>a-z_]+)?\s*(QuotedFragment)?`.
    private func comparison(_ chunk: Range<Int>, tagName: String) throws -> Comparison {
        guard let left = scanner.findFragment(in: chunk) else {
            throw syntaxError("Syntax Error in tag '\(tagName)' - Valid syntax: \(tagName) [expression]")
        }
        let leftExpression = try expression(left, depth: 0)
        let operatorStart = scanner.skipWhitespace(from: left.upperBound, to: chunk.upperBound)
        var operatorEnd = operatorStart
        while operatorEnd < chunk.upperBound && isOperatorByte(source[operatorEnd]) {
            operatorEnd += 1
        }
        guard operatorEnd > operatorStart else {
            return .value(leftExpression)
        }
        let comparisonOperator = try self.comparisonOperator(operatorStart..<operatorEnd)
        let rightStart = scanner.skipWhitespace(from: operatorEnd, to: chunk.upperBound)
        let right = scanner.fragmentEnd(at: rightStart, end: chunk.upperBound).map { rightStart..<$0 }
        let rightExpression = try right.map { try expression($0, depth: 0) } ?? .literal(.null)
        return .binary(leftExpression, comparisonOperator, rightExpression)
    }

    private func isOperatorByte(_ byte: UInt8) -> Bool {
        ASCII.isLowercase(byte) || byte == ASCII.underscore || byte == ASCII.equals || byte == ASCII.bang
            || byte == ASCII.lessThan || byte == ASCII.greaterThan
    }

    private func comparisonOperator(_ range: Range<Int>) throws -> ComparisonOperator {
        guard let match = ComparisonOperator.spellings.first(where: { context.matches(range, $0.bytes) }) else {
            throw ParseFailure.syntax("Unknown operator \(context.text(range))", at: range.lowerBound)
        }
        return match.comparison
    }

    // MARK: for

    /// Shopify's lax `for`: `([\w-]+)\s+in\s+(QuotedFragment+)\s*(reversed)?`, and `limit:`/`offset:` anywhere.
    func forHeader() throws -> ForHeader {
        let invalid = syntaxError("Syntax Error in 'for loop' - Valid syntax: for [item] in [collection]")
        let start = scanner.skipWhitespace(from: markup.lowerBound, to: markup.upperBound)
        let variableEnd = scanner.wordEnd(from: start, to: markup.upperBound, allowingDash: true)
        let inStart = scanner.skipWhitespace(from: variableEnd, to: markup.upperBound)
        let inEnd = inStart + Keyword.inKeyword.count
        let collectionStart = scanner.skipWhitespace(from: inEnd, to: markup.upperBound)
        guard variableEnd > start, inStart > variableEnd, inEnd <= markup.upperBound,
            context.matches(inStart..<inEnd, Keyword.inKeyword), collectionStart > inEnd,
            let collectionEnd = scanner.fragmentsEnd(at: collectionStart, end: markup.upperBound)
        else {
            throw invalid
        }
        let collection = collectionStart..<collectionEnd
        let reversedStart = scanner.skipWhitespace(from: collectionEnd, to: markup.upperBound)
        let reversedEnd = scanner.wordEnd(from: reversedStart, to: markup.upperBound)
        let attributes = try forAttributes()
        return ForHeader(
            variable: context.text(start..<variableEnd),
            collection: try expression(collection, depth: 0),
            collectionText: context.text(collection),
            limit: attributes.limit,
            offset: attributes.offset,
            reversed: context.matches(reversedStart..<reversedEnd, Keyword.reversed)
        )
    }

    private func forAttributes() throws -> (limit: Expression?, offset: ForOffset?) {
        var limit: Expression?
        var offset: ForOffset?
        for attribute in tagAttributes() {
            if context.matches(attribute.key, Keyword.limit) {
                limit = try expression(attribute.value, depth: 0)
            } else if context.matches(attribute.key, Keyword.offset) {
                offset = try forOffset(attribute.value)
            }
        }
        return (limit, offset)
    }

    private func forOffset(_ value: Range<Int>) throws -> ForOffset {
        context.matches(value, Keyword.continueKeyword) ? .continue : .expression(try expression(value, depth: 0))
    }

    /// Shopify's `TagAttributes` scan: every `(\w[\w-]*)\s*:\s*(QuotedFragment)` in the markup, left to right.
    func tagAttributes() -> [(key: Range<Int>, value: Range<Int>)] {
        var found: [(key: Range<Int>, value: Range<Int>)] = []
        var index = markup.lowerBound
        while index < markup.upperBound {
            guard ASCII.isWord(source[index]) else {
                index += 1
                continue
            }
            guard let attribute = keyedFragment(at: index, end: markup.upperBound) else {
                index = scanner.wordEnd(from: index, to: markup.upperBound, allowingDash: true)
                continue
            }
            found.append(attribute)
            index = attribute.value.upperBound
        }
        return found
    }

    // MARK: case and when

    /// Shopify's lax `case`: the first quoted fragment.
    func caseSubject() throws -> Expression {
        guard let subject = scanner.findFragment(in: markup) else {
            throw syntaxError("Syntax Error in tag 'case' - Valid syntax: case [condition]")
        }
        return try expression(subject, depth: 0)
    }

    /// Shopify's lax `when`: quoted fragments separated by `,` or ` or `.
    func whenValues() throws -> [Expression] {
        guard let first = scanner.findFragment(in: markup) else {
            throw syntaxError("Syntax Error in tag 'case' - Valid syntax: {% when [condition] [or condition2...] %}")
        }
        var values = [try expression(first, depth: 0)]
        var index = first.upperBound
        while let next = nextWhenValue(after: index) {
            values.append(try expression(next, depth: 0))
            index = next.upperBound
        }
        return values
    }

    private func nextWhenValue(after index: Int) -> Range<Int>? {
        let separator = scanner.skipWhitespace(from: index, to: markup.upperBound)
        guard separator < markup.upperBound else {
            return nil
        }
        var start: Int
        if source[separator] == ASCII.comma {
            start = separator + 1
        } else {
            let orEnd = separator + Keyword.or.count
            guard separator > index, orEnd < markup.upperBound, context.matches(separator..<orEnd, Keyword.or),
                ASCII.isWhitespace(source[orEnd])
            else {
                return nil
            }
            start = orEnd
        }
        start = scanner.skipWhitespace(from: start, to: markup.upperBound)
        return scanner.fragmentEnd(at: start, end: markup.upperBound).map { start..<$0 }
    }

    func syntaxError(_ message: String) -> ParseFailure {
        ParseFailure.syntax(message, at: tagOffset)
    }

    /// The offset after `\s+word\s+` starting at `index`, if the markup has that there.
    func spacedWordEnd(_ word: [UInt8], at index: Int) -> Int? {
        let wordStart = scanner.skipWhitespace(from: index, to: markup.upperBound)
        let wordEnd = wordStart + word.count
        guard wordStart > index, wordEnd < markup.upperBound, context.matches(wordStart..<wordEnd, word),
            ASCII.isWhitespace(source[wordEnd])
        else {
            return nil
        }
        return scanner.skipWhitespace(from: wordEnd, to: markup.upperBound)
    }
}
