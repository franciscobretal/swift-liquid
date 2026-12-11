/// The HTML escapes output uses under ``OutputEscaping/html``: the five characters `CGI.escapeHTML` escapes, as
/// Shopify's `escape` filter does.
enum HTMLEscaping {
    /// What `byte` is written as, or an empty string when it is written as itself.
    static func replacement(for byte: UInt8) -> String {
        switch byte {
        case ASCII.ampersand: "&amp;"
        case ASCII.lessThan: "&lt;"
        case ASCII.greaterThan: "&gt;"
        case ASCII.doubleQuote: "&quot;"
        case ASCII.singleQuote: "&#39;"
        default: ""
        }
    }

    /// The UTF-8 bytes `byte` takes once escaped.
    static func escapedLength(of byte: UInt8) -> Int {
        switch byte {
        case ASCII.ampersand, ASCII.singleQuote: 5
        case ASCII.lessThan, ASCII.greaterThan: 4
        case ASCII.doubleQuote: 6
        default: 1
        }
    }

    /// The UTF-8 bytes `bytes` take once escaped.
    static func escapedLength(of bytes: [UInt8]) -> Int {
        var extra = 0
        for byte in bytes where needsEscaping(byte) {
            extra += escapedLength(of: byte) - 1
        }
        // Each byte adds at most five, and an array holds fewer than `Int.max / 8` bytes.
        return bytes.count + extra
    }

    /// The UTF-8 bytes `utf8` takes once escaped, read from the string itself.
    static func escapedLength(of utf8: String.UTF8View) -> Int {
        utf8.reduce(0) { $0 + escapedLength(of: $1) }
    }

    /// Appends `piece` to `text`, escaped, without building the escaped text on the way.
    ///
    /// `bytes` holds the piece's UTF-8 bytes, which are read far faster than the string is, and has room after them
    /// that is used here and given back: a long run of text with nothing to escape is appended from the piece as it
    /// is, and everything else (short runs and the escapes between them) is gathered after the piece's bytes and
    /// appended as strings short enough to be held inline, which take no storage of their own.
    static func append(_ piece: String, whoseBytesAre bytes: inout [UInt8], escapedTo text: inout String) {
        let count = bytes.count
        var reached = (index: piece.utf8.startIndex, offset: 0)
        var runStart = 0
        while runStart < count {
            let runEnd = endOfRun(in: bytes, from: runStart, before: count)
            if runEnd - runStart >= longRun {
                appendInlineStrings(of: &bytes, after: count, keepingRemainder: false, to: &text)
                append(runStart..<runEnd, of: piece, after: &reached, to: &text)
            } else {
                gather(runStart..<runEnd, afterTheLastOf: &bytes)
            }
            if runEnd < count {
                bytes.append(contentsOf: replacementBytes(for: bytes[runEnd]))
            }
            if bytes.count - count >= gatheredBeforeAppending {
                appendInlineStrings(of: &bytes, after: count, keepingRemainder: true, to: &text)
            }
            runStart = runEnd + 1
        }
        appendInlineStrings(of: &bytes, after: count, keepingRemainder: false, to: &text)
    }

    /// The UTF-8 bytes a string holds inline, with no storage of its own, on a 64-bit platform. On a 32-bit one a
    /// string holds fewer, and the strings made here allocate: slower, and as correct.
    static let inlineBytes = 15
    /// The shortest run of text with nothing to escape that is appended from the piece itself: one append, where
    /// gathering it would take more than two.
    private static let longRun = 32
    /// How many gathered bytes are appended before more are gathered, so that the room they take stays small.
    private static let gatheredBeforeAppending = 4 * inlineBytes
    /// The most room ``append(_:whoseBytesAre:escapedTo:)`` uses after the piece's bytes: what is gathered before
    /// it is appended, then a run just short of a long one and an escape.
    static let gatheringRoom = gatheredBeforeAppending + longRun + 6

    /// Where the run of bytes with nothing to escape that starts at `start` ends: at the next byte to escape, or at
    /// `count`.
    private static func endOfRun(in bytes: [UInt8], from start: Int, before count: Int) -> Int {
        var end = start
        while end < count, !needsEscaping(bytes[end]) {
            end += 1
        }
        return end
    }

    /// Appends the bytes at `run` of `piece` from the piece itself. `reached` is the last index asked for and its
    /// offset in bytes, so that each index is found from the one before it: in constant time for a native string,
    /// and in one pass over the piece in all for a string bridged from another encoding.
    private static func append(
        _ run: Range<Int>, of piece: String, after reached: inout (index: String.Index, offset: Int),
        to text: inout String
    ) {
        let utf8 = piece.utf8
        let start = utf8.index(reached.index, offsetBy: run.lowerBound - reached.offset)
        let end = utf8.index(start, offsetBy: run.count)
        text += Substring(utf8[start..<end])
        reached = (end, run.upperBound)
    }

    /// Copies the bytes at `run` after the last of `bytes`.
    private static func gather(_ run: Range<Int>, afterTheLastOf bytes: inout [UInt8]) {
        var index = run.lowerBound
        while index < run.upperBound {
            bytes.append(bytes[index])
            index += 1
        }
    }

    /// Appends the bytes gathered after the first `count` of `bytes` as strings of at most ``inlineBytes`` bytes,
    /// and removes them; with `keepingRemainder`, those that do not fill a string stay, for the next call.
    private static func appendInlineStrings(
        of bytes: inout [UInt8], after count: Int, keepingRemainder: Bool, to text: inout String
    ) {
        var start = count
        while bytes.count - start >= (keepingRemainder ? inlineBytes : 1) {
            var end = min(start + inlineBytes, bytes.count)
            // Each string must hold whole scalars, so it does not end before a continuation byte.
            while end < bytes.count, end > start + 1, bytes[end] & 0xC0 == 0x80 {
                end -= 1
            }
            text += String(decoding: bytes[start..<end], as: UTF8.self)
            start = end
        }
        bytes.removeSubrange(count..<start)
    }

    private static let escapedAmpersand = Array("&amp;".utf8)
    private static let escapedLessThan = Array("&lt;".utf8)
    private static let escapedGreaterThan = Array("&gt;".utf8)
    private static let escapedDoubleQuote = Array("&quot;".utf8)
    private static let escapedSingleQuote = Array("&#39;".utf8)

    /// What a byte that ``needsEscaping(_:)`` is written as, as bytes.
    private static func replacementBytes(for byte: UInt8) -> [UInt8] {
        switch byte {
        case ASCII.ampersand: escapedAmpersand
        case ASCII.lessThan: escapedLessThan
        case ASCII.greaterThan: escapedGreaterThan
        case ASCII.doubleQuote: escapedDoubleQuote
        default: escapedSingleQuote
        }
    }

    /// Appends `utf8` to `text`, escaped, read from the string itself: for text of a few bytes, which is not worth
    /// copying out.
    static func append(_ utf8: String.UTF8View, escapedTo text: inout String) {
        var start = utf8.startIndex
        var index = start
        while index != utf8.endIndex {
            let replacement = replacement(for: utf8[index])
            guard replacement.isEmpty else {
                text += Substring(utf8[start..<index])
                text += replacement
                index = utf8.index(after: index)
                start = index
                continue
            }
            index = utf8.index(after: index)
        }
        text += Substring(utf8[start..<index])
    }

    /// Whether `byte` is one of the five escaped. All five are below `@`, so one comparison rules out letters and
    /// every byte of a longer UTF-8 sequence.
    static func needsEscaping(_ byte: UInt8) -> Bool {
        byte < 0x40 && escapedLength(of: byte) != 1
    }
}
