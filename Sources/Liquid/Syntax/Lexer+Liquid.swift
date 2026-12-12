extension Lexer {
    /// A `{% liquid %}` line split into its tag name and markup.
    typealias LineHead = (name: Range<Int>, markup: Range<Int>)

    /// Turns `{% liquid %}` into a `liquidStart` token, one tag token per non-blank line, and a `liquidEnd` token.
    mutating func lexLiquid(markup: Range<Int>, at opening: Int) throws {
        pending.append(Token(kind: .liquidStart, offset: opening))
        var index = markup.lowerBound
        while index < markup.upperBound {
            let line = lineRange(from: index, end: markup.upperBound)
            index = try lexLiquidLine(line, bodyEnd: markup.upperBound)
        }
        pending.append(Token(kind: .liquidEnd, offset: opening))
    }

    /// Lexes one line and returns where the next line starts. A line may open further `liquid` tags that hold the
    /// rest of the line (`liquid liquid echo 1`); they close at the end of the line.
    private mutating func lexLiquidLine(_ line: Range<Int>, bodyEnd: Int) throws -> Int {
        let next = line.upperBound + 1
        guard let head = liquidLineHead(line) else {
            return next
        }
        let (innermost, nesting) = openNestedLiquidTags(head)
        defer { closeNestedLiquidTags(nesting, at: head.name.lowerBound) }
        guard let innermost else {
            return next
        }
        return try appendLiquidLineTag(innermost, nested: nesting > 0, next: next, bodyEnd: bodyEnd)
    }

    /// Emits a `liquidStart` for each `liquid` that starts the line, and returns the head after them, if any, with
    /// how many were opened.
    private mutating func openNestedLiquidTags(_ head: LineHead) -> (innermost: LineHead?, nesting: Int) {
        var current = head
        var nesting = 0
        while matches(current.name, Keyword.liquid) {
            pending.append(Token(kind: .liquidStart, offset: current.name.lowerBound))
            nesting += 1
            guard let inner = liquidLineHead(current.markup) else {
                return (nil, nesting)
            }
            current = inner
        }
        return (current, nesting)
    }

    private mutating func closeNestedLiquidTags(_ count: Int, at offset: Int) {
        pending.append(contentsOf: repeatElement(Token(kind: .liquidEnd, offset: offset), count: count))
    }

    /// Emits the tag a line holds and returns where lexing resumes: after the line, or after the `endcomment` of a
    /// `comment` it opens.
    private mutating func appendLiquidLineTag(_ head: LineHead, nested: Bool, next: Int, bodyEnd: Int) throws -> Int {
        let offset = head.name.lowerBound
        if opensVerbatimBody(head.name) {
            let name = String(decoding: source[head.name], as: UTF8.self)
            throw ParseFailure.syntax("'\(name)' tag was never closed", at: offset)
        }
        guard matches(head.name, Keyword.comment) else {
            pending.append(Token(kind: .tag(name: head.name, markup: head.markup), offset: offset))
            return next
        }
        guard !nested else {
            // The comment would have to close on the line of the nested `liquid` that opened it, which it cannot.
            throw ParseFailure.syntax("'comment' tag was never closed", at: offset)
        }
        let end = try skipLiquidComment(min(next, bodyEnd)..<bodyEnd, opening: offset)
        pending.append(Token(kind: .comment, offset: offset))
        return end
    }

    /// Whether the tag named at `name` has a body kept as written, which a line of `{% liquid %}` cannot hold.
    private func opensVerbatimBody(_ name: Range<Int>) -> Bool {
        matches(name, Keyword.raw) || matches(name, Keyword.doc) || verbatimBlock(named: name) != nil
    }

    /// Skips the lines of a comment inside `{% liquid %}` up to its `endcomment`, counting nested comments.
    private func skipLiquidComment(_ body: Range<Int>, opening: Int) throws -> Int {
        var depth = 1
        var index = body.lowerBound
        while index < body.upperBound {
            let line = lineRange(from: index, end: body.upperBound)
            index = line.upperBound + 1
            guard let head = liquidLineHead(line) else {
                continue
            }
            if matches(head.name, Keyword.raw) {
                throw ParseFailure.syntax("'raw' tag was never closed", at: opening)
            }
            depth += commentDepthChange(head.name)
            if depth == 0 {
                return index
            }
        }
        throw ParseFailure.syntax("'comment' tag was never closed", at: opening)
    }

    private func lineRange(from start: Int, end: Int) -> Range<Int> {
        let lineEnd = source[start..<end].firstIndex(of: ASCII.newline) ?? end
        return start..<lineEnd
    }

    /// A line's tag name is `#`, a word, or for anything else its first run of non-whitespace, which the parser
    /// then reports as an unknown tag.
    private func liquidLineHead(_ line: Range<Int>) -> LineHead? {
        let start = skipWhitespace(from: line.lowerBound, to: line.upperBound)
        var end = line.upperBound
        while end > start && ASCII.isWhitespace(source[end - 1]) {
            end -= 1
        }
        guard start < end else {
            return nil
        }
        if let head = tagHead(in: start..<end) {
            return head
        }
        let nameEnd = source[start..<end].firstIndex(where: ASCII.isWhitespace) ?? end
        return (start..<nameEnd, skipWhitespace(from: nameEnd, to: end)..<end)
    }
}
