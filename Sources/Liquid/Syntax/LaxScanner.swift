/// Byte-level equivalents of the regular expressions Shopify's lax parser is built on.
///
/// A *quoted fragment* is Shopify's `QuotedFragment`: a quoted string on its own, or a run of bytes other than
/// whitespace, `,`, `|` and quotes, which may contain quoted strings.
struct LaxScanner {
    let source: [UInt8]

    func isFragmentByte(_ byte: UInt8) -> Bool {
        !ASCII.isWhitespace(byte) && byte != ASCII.comma && byte != ASCII.pipe && !ASCII.isQuote(byte)
    }

    /// The offset after the quote closing the string that starts at `start`, if it closes before `end`.
    func quotedEnd(at start: Int, end: Int) -> Int? {
        source[(start + 1)..<end].firstIndex(of: source[start]).map { $0 + 1 }
    }

    /// The end of the quoted fragment starting exactly at `start`, if one does.
    func fragmentEnd(at start: Int, end: Int) -> Int? {
        guard start < end else {
            return nil
        }
        if ASCII.isQuote(source[start]) {
            return quotedEnd(at: start, end: end)
        }
        var index = start
        while index < end, let next = fragmentStep(at: index, end: end) {
            index = next
        }
        return index > start ? index : nil
    }

    private func fragmentStep(at index: Int, end: Int) -> Int? {
        let byte = source[index]
        if isFragmentByte(byte) {
            return index + 1
        }
        return ASCII.isQuote(byte) ? quotedEnd(at: index, end: end) : nil
    }

    /// The first quoted fragment in `range`.
    func findFragment(in range: Range<Int>) -> Range<Int>? {
        var index = range.lowerBound
        while index < range.upperBound {
            if let end = fragmentEnd(at: index, end: range.upperBound) {
                return index..<end
            }
            index += 1
        }
        return nil
    }

    /// The end of consecutive quoted fragments starting at `start` (Shopify's `QuotedFragment+`).
    func fragmentsEnd(at start: Int, end: Int) -> Int? {
        guard var index = fragmentEnd(at: start, end: end) else {
            return nil
        }
        while let next = fragmentEnd(at: index, end: end) {
            index = next
        }
        return index
    }

    func skipWhitespace(from start: Int, to end: Int) -> Int {
        var index = start
        while index < end && ASCII.isWhitespace(source[index]) {
            index += 1
        }
        return index
    }

    func trimmed(_ range: Range<Int>) -> Range<Int> {
        let start = skipWhitespace(from: range.lowerBound, to: range.upperBound)
        var end = range.upperBound
        while end > start && ASCII.isWhitespace(source[end - 1]) {
            end -= 1
        }
        return start..<end
    }

    /// The end of a run of `\w` bytes, and of `-` when `allowingDash`.
    func wordEnd(from start: Int, to end: Int, allowingDash: Bool = false) -> Int {
        var index = start
        while index < end && (ASCII.isWord(source[index]) || (allowingDash && source[index] == ASCII.dash)) {
            index += 1
        }
        return index
    }

    /// The first run of `\w` bytes in `range`.
    func firstWord(in range: Range<Int>) -> Range<Int>? {
        guard let start = source[range].firstIndex(where: ASCII.isWord) else {
            return nil
        }
        return start..<wordEnd(from: start, to: range.upperBound)
    }

    func containsWhitespace(_ range: Range<Int>) -> Bool {
        source[range].contains(where: ASCII.isWhitespace)
    }

    /// The `]` matching each `[` in `range` that has one, found in one pass with a stack.
    func bracketMatches(in range: Range<Int>) -> [Int: Int] {
        var matches: [Int: Int] = [:]
        var open: [Int] = []
        for index in range {
            if source[index] == ASCII.openSquare {
                open.append(index)
            } else if source[index] == ASCII.closeSquare, let start = open.popLast() {
                matches[start] = index
            }
        }
        return matches
    }
}
