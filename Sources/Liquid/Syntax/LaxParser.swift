/// Recovers from markup the strict grammar rejects, the way Shopify's lax parser does.
///
/// Used in ``SyntaxMode/lax`` and ``SyntaxMode/warn`` after the strict grammar fails. It keeps what it can read and
/// skips the rest; what it cannot read at all is still a syntax error.
struct LaxParser {
    let context: ParseContext
    let markup: Range<Int>
    /// The offset of the tag or output, where errors about the markup as a whole are reported.
    let tagOffset: Int
    let scanner: LaxScanner
    private let brackets: [Int: Int]

    init(context: ParseContext, markup: Range<Int>, tagOffset: Int) {
        self.context = context
        self.markup = markup
        self.tagOffset = tagOffset
        scanner = LaxScanner(source: context.source)
        brackets = context.source[markup].contains(ASCII.openSquare) ? scanner.bracketMatches(in: markup) : [:]
    }

    var source: [UInt8] {
        context.source
    }

    // MARK: Variables

    /// Shopify's lax `Variable`: the first quoted fragment, then `| filter: arguments` segments.
    func variable() throws -> FilteredExpression {
        guard let name = scanner.findFragment(in: markup) else {
            return FilteredExpression(expression: .literal(.null))
        }
        let expression = try self.expression(name, depth: 0)
        let rest = name.upperBound..<markup.upperBound
        guard let pipe = source[rest].firstIndex(of: ASCII.pipe) else {
            return FilteredExpression(expression: expression)
        }
        let filters = try filterSegments(in: (pipe + 1)..<markup.upperBound).compactMap(filterCall)
        return FilteredExpression(expression: expression, filters: filters)
    }

    /// Shopify's `FilterParser` scan: each run of whitespace, commas and quoted fragments is one filter. A pipe ends a
    /// run, and so does a quote that never closes, which is skipped.
    private func filterSegments(in range: Range<Int>) -> [Range<Int>] {
        var segments: [Range<Int>] = []
        var index = range.lowerBound
        while index < range.upperBound {
            let end = filterRunEnd(from: index, end: range.upperBound)
            if end > index {
                segments.append(index..<end)
            }
            index = max(end, index + 1)
        }
        return segments
    }

    private func filterRunEnd(from start: Int, end: Int) -> Int {
        var index = start
        while index < end {
            if ASCII.isWhitespace(source[index]) || source[index] == ASCII.comma {
                index += 1
            } else if let next = scanner.fragmentEnd(at: index, end: end) {
                index = next
            } else {
                break
            }
        }
        return index
    }

    private func filterCall(_ segment: Range<Int>) throws -> FilterCall? {
        guard let name = scanner.firstWord(in: segment) else {
            return nil
        }
        let filter = try context.resolveFilter(named: name)
        var positional: [Expression] = []
        var keyword: [KeywordArgument] = []
        for argument in filterArguments(in: name.upperBound..<segment.upperBound) {
            if let key = argument.key {
                keyword.append(
                    KeywordArgument(name: context.text(key), value: try expression(argument.value, depth: 0)))
            } else {
                positional.append(try expression(argument.value, depth: 0))
            }
        }
        return FilterCall(filter: filter, positional: positional, keyword: keyword, sourceOffset: name.lowerBound)
    }

    /// Shopify's `(?:[:,])\s*((?:\w+\s*:\s*)?QuotedFragment)`, scanned left to right.
    private func filterArguments(in range: Range<Int>) -> [(key: Range<Int>?, value: Range<Int>)] {
        var arguments: [(key: Range<Int>?, value: Range<Int>)] = []
        var index = range.lowerBound
        while let separator = source[index..<range.upperBound].firstIndex(where: isArgumentSeparator) {
            let start = scanner.skipWhitespace(from: separator + 1, to: range.upperBound)
            guard let argument = filterArgument(at: start, end: range.upperBound) else {
                index = separator + 1
                continue
            }
            arguments.append(argument)
            index = argument.value.upperBound
        }
        return arguments
    }

    private func isArgumentSeparator(_ byte: UInt8) -> Bool {
        byte == ASCII.colon || byte == ASCII.comma
    }

    private func filterArgument(at start: Int, end: Int) -> (key: Range<Int>?, value: Range<Int>)? {
        if let keyed = keyedFragment(at: start, end: end) {
            return keyed
        }
        return scanner.fragmentEnd(at: start, end: end).map { (nil, start..<$0) }
    }

    /// `\w+\s*:\s*QuotedFragment` starting at `start`.
    func keyedFragment(at start: Int, end: Int) -> (key: Range<Int>, value: Range<Int>)? {
        let keyEnd = scanner.wordEnd(from: start, to: end, allowingDash: true)
        guard keyEnd > start, ASCII.isWord(source[start]) else {
            return nil
        }
        let colon = scanner.skipWhitespace(from: keyEnd, to: end)
        guard colon < end, source[colon] == ASCII.colon else {
            return nil
        }
        let valueStart = scanner.skipWhitespace(from: colon + 1, to: end)
        return scanner.fragmentEnd(at: valueStart, end: end).map { (start..<keyEnd, valueStart..<$0) }
    }

    // MARK: Expressions

    /// Shopify's lax `Expression.parse`: quoted strings, literals, ranges, numbers, else a variable lookup.
    func expression(_ range: Range<Int>, depth: Int) throws -> Expression {
        guard depth < context.maxDepth else {
            throw context.depthExceeded(at: range.lowerBound)
        }
        let range = scanner.trimmed(range)
        if let simple = simpleExpression(range) {
            return simple
        }
        if let rangeExpression = try self.rangeExpression(range, depth: depth) {
            return rangeExpression
        }
        if let number = try number(range) {
            return .literal(number)
        }
        return try variableLookup(range, depth: depth)
    }

    private func simpleExpression(_ range: Range<Int>) -> Expression? {
        guard let first = range.first.map({ source[$0] }) else {
            return .literal(.null)
        }
        if ASCII.isQuote(first) && source[range.upperBound - 1] == first {
            let content = (range.lowerBound + 1)..<max(range.lowerBound + 1, range.upperBound - 1)
            return .literal(.string(context.text(content)))
        }
        return LiteralKeyword.expression(range, in: source)
    }

    /// `(lower..upper)`, where neither bound contains whitespace.
    private func rangeExpression(_ range: Range<Int>, depth: Int) throws -> Expression? {
        guard range.count >= 2, source[range.lowerBound] == ASCII.openRound,
            source[range.upperBound - 1] == ASCII.closeRound
        else {
            return nil
        }
        let inner = (range.lowerBound + 1)..<(range.upperBound - 1)
        guard let dots = lastDotDot(in: inner) else {
            return nil
        }
        let lower = scanner.trimmed(inner.lowerBound..<dots)
        let upper = scanner.trimmed((dots + 2)..<inner.upperBound)
        guard !lower.isEmpty, !upper.isEmpty, !scanner.containsWhitespace(lower), !scanner.containsWhitespace(upper)
        else {
            return nil
        }
        return .range(lower: try expression(lower, depth: depth + 1), upper: try expression(upper, depth: depth + 1))
    }

    private func lastDotDot(in range: Range<Int>) -> Int? {
        guard range.count >= 2 else {
            return nil
        }
        return stride(from: range.upperBound - 2, through: range.lowerBound, by: -1).first {
            source[$0] == ASCII.dot && source[$0 + 1] == ASCII.dot
        }
    }

    /// `-?\d+` as an integer; `-?\d[\d.]+` as the leading `digits.digits` of it, as Ruby's `to_f` reads it. A number
    /// too large for a finite `Double` is a syntax error.
    private func number(_ range: Range<Int>) throws -> LiquidValue? {
        let digitsStart = source[range.lowerBound] == ASCII.dash ? range.lowerBound + 1 : range.lowerBound
        guard digitsStart < range.upperBound, ASCII.isDigit(source[digitsStart]) else {
            return nil
        }
        guard source[digitsStart..<range.upperBound].allSatisfy({ ASCII.isDigit($0) || $0 == ASCII.dot }) else {
            return nil
        }
        let end = leadingFloatEnd(from: digitsStart, to: range.upperBound)
        guard let number = NumberLiteral.parse(source[range.lowerBound..<end]) else {
            throw ParseFailure.syntax("Invalid number '\(context.text(range.lowerBound..<end))'", at: range.lowerBound)
        }
        return number
    }

    private func leadingFloatEnd(from start: Int, to end: Int) -> Int {
        let integerEnd = source[start..<end].firstIndex(of: ASCII.dot) ?? end
        guard integerEnd + 1 < end, ASCII.isDigit(source[integerEnd + 1]) else {
            return integerEnd
        }
        return source[(integerEnd + 1)..<end].firstIndex(of: ASCII.dot) ?? end
    }

    // MARK: Variable lookups

    /// Shopify's lax `VariableLookup`: balanced `[…]` groups and `[\w-]+\??` words, anything else skipped.
    private func variableLookup(_ range: Range<Int>, depth: Int) throws -> Expression {
        var segments: [PathSegment] = []
        var index = range.lowerBound
        while index < range.upperBound {
            let (segment, next) = try lookupSegment(at: index, end: range.upperBound, depth: depth)
            index = next
            segment.map { segments.append($0) }
        }
        guard let root = segments.first else {
            return .literal(.null)
        }
        return .path(VariablePath(root: Self.plainRoot(root), lookups: Array(segments.dropFirst())))
    }

    /// The root of a path, which is a variable name even when it is `size`, `first` or `last`.
    private static func plainRoot(_ segment: PathSegment) -> PathSegment {
        guard case .command(let name) = segment else {
            return segment
        }
        return .key(name)
    }

    private func lookupSegment(at index: Int, end: Int, depth: Int) throws -> (PathSegment?, Int) {
        let byte = source[index]
        if byte == ASCII.openSquare, let close = brackets[index], close < end {
            let key = try expression((index + 1)..<close, depth: depth + 1)
            return (PathSegment(key), close + 1)
        }
        guard ASCII.isWord(byte) || byte == ASCII.dash else {
            return (nil, index + 1)
        }
        var wordEnd = scanner.wordEnd(from: index, to: end, allowingDash: true)
        if wordEnd < end && source[wordEnd] == ASCII.question {
            wordEnd += 1
        }
        return (.dot(context.text(index..<wordEnd)), wordEnd)
    }
}
