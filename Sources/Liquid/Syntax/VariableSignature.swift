/// Shopify's `VariableSignature+`, the name of an `assign` or a `capture`: units of an optional `(`, one byte of
/// `[\w\-.\[\]]` and an optional `)`, as in `a.b`, `list[0]` or `(name)`. The parentheses are part of the name.
struct VariableSignature {
    let source: [UInt8]

    /// The leftmost signature in `range` that `follows` accepts, given the index just past it, or `nil`.
    ///
    /// Every start inside one run of units ends where the run does, so a run that `follows` rejects is skipped whole,
    /// which keeps the search linear.
    func first(in range: Range<Int>, followedBy follows: (Int) -> Bool = { _ in true }) -> Range<Int>? {
        var index = range.lowerBound
        while index < range.upperBound {
            let end = runEnd(from: index, to: range.upperBound)
            if end > index && follows(end) {
                return index..<end
            }
            index = max(end, index + 1)
        }
        return nil
    }

    /// The end of the longest run of units starting at `start`, or `start` when none starts there.
    private func runEnd(from start: Int, to end: Int) -> Int {
        var index = start
        while let next = unitEnd(from: index, to: end) {
            index = next
        }
        return index
    }

    private func unitEnd(from start: Int, to end: Int) -> Int? {
        let body = start < end && source[start] == ASCII.openRound ? start + 1 : start
        guard body < end, Self.isNameByte(source[body]) else {
            return nil
        }
        return body + 1 < end && source[body + 1] == ASCII.closeRound ? body + 2 : body + 1
    }

    private static func isNameByte(_ byte: UInt8) -> Bool {
        ASCII.isWord(byte) || byte == ASCII.dash || byte == ASCII.dot || byte == ASCII.openSquare
            || byte == ASCII.closeSquare
    }
}
