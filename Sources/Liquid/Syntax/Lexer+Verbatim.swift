extension Lexer {
    /// `raw` or `doc`: the body runs to the first tag that closes it, read as Shopify reads it.
    mutating func lexVerbatim(_ tag: VerbatimTag, markup: Range<Int>, at opening: Int) throws {
        let closing = try findClosingTag(tag.closer, from: position, opening: opening)
        pending.append(Token(kind: .verbatim(tag, body: position..<closing.start, markup: markup), offset: opening))
        position = closing.end
        trimNextText = closing.trimsRight
    }

    /// A host's block whose body is kept as written: the body runs to the first tag that closes it, found as `raw`
    /// finds `endraw`.
    mutating func lexVerbatimBlock(
        _ block: any LiquidBlock.Type, name: Range<Int>, markup: Range<Int>, at opening: Int
    ) throws {
        let blockName = String(decoding: source[name], as: UTF8.self)
        let closer = VerbatimCloser(name: blockName, endName: Array(("end" + blockName).utf8), forbiddenNested: nil)
        let closing = try findClosingTag(closer, from: position, opening: opening)
        let body = position..<closing.start
        let token = VerbatimBlockToken(block: block, name: name, markup: markup, body: body)
        pending.append(Token(kind: .verbatimBlock(token), offset: opening))
        position = closing.end
        trimNextText = closing.trimsRight
    }

    /// Skips a comment's body as Shopify does: nested `comment` tags are counted, `raw` bodies inside are skipped,
    /// and every other tag is ignored without being parsed.
    mutating func lexComment(at opening: Int) throws {
        var depth = 1
        var index = position
        while let token = nextMarkupToken(from: index) {
            index = token.end
            guard token.opensWithTag, let name = tagHead(in: tagInner(token))?.name else {
                continue
            }
            if matches(name, Keyword.raw) {
                index = try findClosingTag(VerbatimTag.raw.closer, from: index, opening: opening).end
                continue
            }
            depth += commentDepthChange(name)
            guard depth == 0 else {
                continue
            }
            pending.append(Token(kind: .comment, offset: opening))
            position = index
            trimNextText = source[token.end - 3] == ASCII.dash
            return
        }
        throw ParseFailure.syntax("'comment' tag was never closed", at: opening)
    }

    func commentDepthChange(_ name: Range<Int>) -> Int {
        if matches(name, Keyword.comment) {
            return 1
        }
        return matches(name, Keyword.endcomment) ? -1 : 0
    }

    /// The tag that closes a `raw` or `doc` body starting at `start`: the first token that ends with `%}` and whose
    /// last `{%` names the end tag (Shopify's `FullTokenPossiblyInvalid`). When no `%}` is left, nothing can close
    /// the body, so the search stops there instead of scanning on.
    private func findClosingTag(_ tag: VerbatimCloser, from start: Int, opening: Int) throws -> ClosingTag {
        var index = start
        while let token = nextMarkupToken(from: index) {
            index = token.end
            guard token.endsWithTagEnd, let name = lastTagName(in: token) else {
                continue
            }
            if let nested = tag.forbiddenNested, matches(name.word, nested) {
                throw ParseFailure.syntax(
                    "Syntax Error in '\(tag.name)' - Nested \(tag.name) tags are not allowed", at: opening)
            }
            if matches(name.word, tag.endName) {
                return ClosingTag(start: name.open, end: token.end, trimsRight: source[token.end - 3] == ASCII.dash)
            }
        }
        throw ParseFailure.syntax("'\(tag.name)' tag was never closed", at: opening)
    }

    /// The bytes after a tag token's `{%` and optional `-`, up to its `%}`.
    private func tagInner(_ token: MarkupToken) -> Range<Int> {
        let start = byte(at: token.start + 2) == ASCII.dash ? token.start + 3 : token.start + 2
        return start..<max(start, token.end - 2)
    }

    /// The last `{%` in `token` that is followed by an optional `-`, whitespace and a word, with that word.
    private func lastTagName(in token: MarkupToken) -> (open: Int, word: Range<Int>)? {
        var found: (open: Int, word: Range<Int>)?
        var index = token.start
        while let open = tagStart(from: index, before: token.end - 2) {
            index = open + 2
            let wordStart = skipWhitespace(from: byte(at: index) == ASCII.dash ? index + 1 : index, to: token.end)
            let wordEnd = self.wordEnd(from: wordStart, to: token.end)
            if wordEnd > wordStart {
                found = (open, wordStart..<wordEnd)
            }
        }
        return found
    }
}
