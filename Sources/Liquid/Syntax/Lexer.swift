/// Splits template source into text, output and tag tokens the way Shopify's tokenizer does, applying whitespace
/// control and passing `raw`, `comment` and `doc` bodies through verbatim.
///
/// The parser pulls tokens one at a time, so a template's tokens never exist all at once: the lexer reads up to the
/// next delimiter and keeps only the tokens that reading produced. Every scan moves forward through the bytes and
/// none recurses, so lexing is linear in the size of the source.
struct Lexer {
    let context: ParseContext
    let source: [UInt8]
    var position = 0
    var trimNextText = false
    /// The tokens read from the last delimiter, waiting to be handed out. Whitespace control only ever trims text
    /// read together with the delimiter that trims it, so it never needs a token already handed out.
    var pending: [Token] = []
    private var handedOut = 0
    /// The host's blocks whose bodies are kept as written, by name; empty for most environments, which then pay
    /// nothing for them.
    let verbatimBlocks: VerbatimBlockTable

    init(context: ParseContext) {
        self.context = context
        source = context.source
        verbatimBlocks = context.environment.verbatimBlocks
    }

    /// The next token, or `nil` after the last.
    mutating func next() throws -> Token? {
        while handedOut == pending.count {
            guard position < source.count else {
                return nil
            }
            pending.removeAll(keepingCapacity: true)
            handedOut = 0
            try lexToNextDelimiter()
        }
        defer { handedOut += 1 }
        return pending[handedOut]
    }

    /// Reads the text up to the next `{{` or `{%` and the token or tokens that start there.
    private mutating func lexToNextDelimiter() throws {
        guard let start = delimiterStart(from: position) else {
            appendText(position..<source.count)
            position = source.count
            return
        }
        appendText(position..<start)
        if source[start + 1] == ASCII.openBrace {
            try lexOutput(at: start)
        } else {
            try lexTag(at: start)
        }
    }

    // MARK: Text and whitespace control

    private mutating func appendText(_ range: Range<Int>) {
        var lower = range.lowerBound
        if trimNextText {
            lower = skipWhitespace(from: lower, to: range.upperBound)
            trimNextText = false
        }
        guard lower < range.upperBound else {
            return
        }
        pending.append(Token(kind: .text(lower..<range.upperBound), offset: lower))
    }

    private mutating func trimPreviousText() {
        guard let last = pending.last, case .text(let range) = last.kind else {
            return
        }
        var upper = range.upperBound
        while upper > range.lowerBound && ASCII.isWhitespace(source[upper - 1]) {
            upper -= 1
        }
        if upper == range.lowerBound {
            pending.removeLast()
        } else {
            pending[pending.count - 1].kind = .text(range.lowerBound..<upper)
        }
    }

    // MARK: Output

    private mutating func lexOutput(at start: Int) throws {
        guard let end = variableTokenEnd(from: start + 2), end.closesOutput else {
            throw ParseFailure.syntax("Variable '{{' was not properly terminated with '}}'", at: start)
        }
        let close = end.end - 2
        let trimsLeft = byte(at: start + 2) == ASCII.dash
        let trimsRight = close - 1 >= start + 2 && source[close - 1] == ASCII.dash
        if trimsLeft {
            trimPreviousText()
        }
        let markupStart = start + (trimsLeft ? 3 : 2)
        let markupEnd = max(markupStart, trimsRight ? close - 1 : close)
        pending.append(Token(kind: .output(markupStart..<markupEnd), offset: start))
        trimNextText = trimsRight
        position = end.end
    }

    // MARK: Tags

    private mutating func lexTag(at start: Int) throws {
        guard let close = tagEnd(from: start + 2) else {
            throw ParseFailure.syntax("Tag '{%' was not properly terminated with '%}'", at: start)
        }
        let trimsLeft = byte(at: start + 2) == ASCII.dash
        let innerStart = start + (trimsLeft ? 3 : 2)
        let trimsRight = close - 1 >= innerStart && source[close - 1] == ASCII.dash
        if trimsLeft {
            trimPreviousText()
        }
        position = close + 2
        trimNextText = trimsRight
        let inner = innerStart..<(trimsRight ? close - 1 : close)
        guard let head = tagHead(in: inner) else {
            throw ParseFailure.syntax("Tag '{%' has no name", at: start)
        }
        try appendTag(name: head.name, markup: head.markup, at: start)
    }

    private mutating func appendTag(name: Range<Int>, markup: Range<Int>, at start: Int) throws {
        if matches(name, Keyword.raw) {
            try lexVerbatim(.raw, markup: markup, at: start)
        } else if matches(name, Keyword.comment) {
            try lexComment(at: start)
        } else if matches(name, Keyword.doc) {
            try lexVerbatim(.doc, markup: markup, at: start)
        } else if matches(name, Keyword.liquid) {
            try lexLiquid(markup: markup, at: start)
        } else if let block = verbatimBlock(named: name) {
            try lexVerbatimBlock(block, markup: markup, at: start)
        } else {
            pending.append(Token(kind: .tag(name: name, markup: markup), offset: start))
        }
    }

    /// The position in the environment's ``VerbatimBlockTable`` of the host's block named by the bytes at `name`,
    /// when its body is kept as written.
    func verbatimBlock(named name: Range<Int>) -> Int32? {
        guard !verbatimBlocks.isEmpty else {
            return nil
        }
        return verbatimBlocks.index(named: name, in: source)
    }

    /// A tag's name is `#` or a run of word bytes; its markup is the rest after whitespace.
    func tagHead(in inner: Range<Int>) -> (name: Range<Int>, markup: Range<Int>)? {
        let nameStart = skipWhitespace(from: inner.lowerBound, to: inner.upperBound)
        guard nameStart < inner.upperBound else {
            return nil
        }
        let nameEnd = source[nameStart] == ASCII.hash ? nameStart + 1 : wordEnd(from: nameStart, to: inner.upperBound)
        guard nameEnd > nameStart else {
            return nil
        }
        let markupStart = skipWhitespace(from: nameEnd, to: inner.upperBound)
        return (nameStart..<nameEnd, markupStart..<inner.upperBound)
    }

    // MARK: Tokens as Shopify's tokenizer delimits them

    /// The next `{{` or `{%` token at or after `start`, or `nil` when there is none or it never ends.
    func nextMarkupToken(from start: Int) -> MarkupToken? {
        guard let open = delimiterStart(from: start) else {
            return nil
        }
        guard source[open + 1] == ASCII.openBrace else {
            return tagEnd(from: open + 2).map {
                MarkupToken(start: open, end: $0 + 2, opensWithTag: true, endsWithTagEnd: true)
            }
        }
        return variableTokenEnd(from: open + 2).map {
            MarkupToken(start: open, end: $0.end, opensWithTag: false, endsWithTagEnd: endsWithTagEnd($0))
        }
    }

    /// Whether a `{{` token ends with `%}`: one that met a `{%` before its `}` does, and so does one cut at a single
    /// `}` right after a `%`, such as `{{% endraw %}`, because Shopify's tokenizer looks for `{%` only after the `{{`.
    private func endsWithTagEnd(_ variable: VariableTokenEnd) -> Bool {
        variable.becameTag || (!variable.closesOutput && byte(at: variable.end - 2) == ASCII.percent)
    }

    /// Where the `{{` token whose content starts at `start` ends: after its first `}` and a second `}` right after
    /// it, or, when a `{%` comes before any `}`, after the next `%}`. `nil` when it never ends.
    func variableTokenEnd(from start: Int) -> VariableTokenEnd? {
        var index = start
        while let found = source[index...].firstIndex(where: isBrace) {
            if source[found] == ASCII.closeBrace {
                let closesOutput = byte(at: found + 1) == ASCII.closeBrace
                return VariableTokenEnd(
                    end: found + (closesOutput ? 2 : 1), closesOutput: closesOutput, becameTag: false)
            }
            if byte(at: found + 1) == ASCII.percent {
                return tagEnd(from: found + 2).map {
                    VariableTokenEnd(end: $0 + 2, closesOutput: false, becameTag: true)
                }
            }
            index = found + 1
        }
        return nil
    }

    private func isBrace(_ byte: UInt8) -> Bool {
        byte == ASCII.openBrace || byte == ASCII.closeBrace
    }

    // MARK: Bytes

    /// The offset of the first `{{` or `{%` at or after `start`.
    func delimiterStart(from start: Int) -> Int? {
        pairStart(ASCII.openBrace, from: start) { $0 == ASCII.openBrace || $0 == ASCII.percent }
    }

    /// The offset of the first `{%` at or after `start`, and before `limit` when one is given.
    func tagStart(from start: Int, before limit: Int? = nil) -> Int? {
        pairStart(ASCII.openBrace, from: start, before: limit) { $0 == ASCII.percent }
    }

    /// The offset of the `%` of the first `%}` at or after `start`.
    func tagEnd(from start: Int) -> Int? {
        pairStart(ASCII.percent, from: start) { $0 == ASCII.closeBrace }
    }

    /// The offset of the first `first` byte at or after `start`, and before `limit` when one is given, whose next
    /// byte `second` accepts.
    private func pairStart(
        _ first: UInt8, from start: Int, before limit: Int? = nil, followedBy second: (UInt8) -> Bool
    ) -> Int? {
        let end = min(source.count - 1, limit ?? source.count)
        var index = start
        while index < end, let found = source[index..<end].firstIndex(of: first) {
            if second(source[found + 1]) {
                return found
            }
            index = found + 1
        }
        return nil
    }

    func byte(at offset: Int) -> UInt8? {
        offset < source.count ? source[offset] : nil
    }

    func matches(_ range: Range<Int>, _ keyword: [UInt8]) -> Bool {
        range.count == keyword.count && source[range].elementsEqual(keyword)
    }

    func skipWhitespace(from start: Int, to end: Int) -> Int {
        var index = start
        while index < end && ASCII.isWhitespace(source[index]) {
            index += 1
        }
        return index
    }

    func wordEnd(from start: Int, to end: Int) -> Int {
        var index = start
        while index < end && ASCII.isWord(source[index]) {
            index += 1
        }
        return index
    }
}
