/// The text a render writes, with its size in UTF-8 bytes counted on every write.
///
/// ``Template/render(_:)`` returns a `String` and needs no buffer. Pass one to
/// ``Template/render(_:into:options:)`` to keep its storage from one render to the next, or to write several
/// renders one after the other into the same text:
///
/// ```swift
/// var buffer = OutputBuffer()
/// let template = try Environment().parse("<li>{{ page.title }}</li>")
/// for page in ["Home", "About"] {
///     try template.render(["page": ["title": .string(page)]], into: &buffer)
/// }
/// // buffer.text == "<li>Home</li><li>About</li>"
/// ```
///
/// Each render counts only the bytes it writes against ``LiquidLimits/maxOutputBytes``, so a buffer that already
/// holds text does not shorten the next render's allowance.
public struct OutputBuffer: Sendable {
    /// The text written so far.
    public private(set) var text: String
    /// The size of ``text`` in UTF-8 bytes.
    public private(set) var byteCount: Int
    /// The byte count a write may not go past.
    var limit = Int.max
    /// The limit reported when a write would go past ``limit``.
    var limitKind = LimitKind.outputBytes
    /// The bytes of the piece being escaped; empty between writes, its storage kept from one to the next.
    private var pieceBytes: [UInt8] = []
    /// The most bytes of storage ``pieceBytes`` keeps between writes.
    private static let keptPieceCapacity = 16_384
    /// The longest piece, in bytes, escaped without copying its bytes out: what a string holds inline.
    private static let shortPiece = 15
    /// The most bytes escaping one character adds: `"` becomes `&quot;`. A piece that grows by no more has one
    /// character to escape.
    private static let longestEscapeGrowth = 5

    /// Creates an empty buffer.
    public init() {
        text = ""
        byteCount = 0
    }

    /// Creates an empty buffer with room for `capacity` UTF-8 bytes before it grows.
    ///
    /// - Parameter capacity: The bytes to reserve; a negative value reserves nothing.
    public init(reservingCapacity capacity: Int) {
        self.init()
        text.reserveCapacity(max(0, capacity))
    }

    /// Removes the text, keeping the storage for the next render.
    public mutating func removeAll() {
        text.removeAll(keepingCapacity: true)
        byteCount = 0
    }

    /// A buffer for text that is assigned rather than written, such as a `capture` body, bounded by `limit` bytes.
    static func assignment(limit: Int) -> OutputBuffer {
        var buffer = OutputBuffer()
        buffer.limit = limit
        buffer.limitKind = .assignBytes
        return buffer
    }

    /// Appends `piece`, or returns `false` and appends nothing when it would take the buffer past its limit.
    mutating func append(_ piece: String) -> Bool {
        let count = piece.utf8.count
        guard count <= limit - byteCount else {
            return false
        }
        text += piece
        byteCount += count
        return true
    }

    /// Appends `piece` with `&`, `<`, `>`, `"` and `'` escaped as HTML, or returns `false` and appends nothing when
    /// the escaped text would take the buffer past its limit.
    mutating func appendEscapingHTML(_ piece: String) -> Bool {
        guard piece.utf8.count > Self.shortPiece else {
            return appendEscapingShort(piece)
        }
        // Reading a string a byte at a time costs far more than reading an array; copying the bytes out is one
        // `memcpy`, which pays for itself on all but short text.
        pieceBytes.append(contentsOf: piece.utf8)
        defer { forgetPiece() }
        let escapedCount = HTMLEscaping.escapedLength(of: pieceBytes)
        guard escapedCount <= limit - byteCount else {
            return false
        }
        byteCount += escapedCount
        guard escapedCount != pieceBytes.count else {
            text += piece
            return true
        }
        guard escapedCount - pieceBytes.count > Self.longestEscapeGrowth else {
            appendEscapedRuns(of: piece)
            return true
        }
        text += HTMLEscaping.escaped(pieceBytes, length: escapedCount)
        return true
    }

    /// Appends `piece`, whose bytes are in ``pieceBytes``, a run of unescaped text at a time, so that nothing is
    /// built on the way to the buffer: cheaper than building the escaped text first when one character is escaped,
    /// dearer when several are. The bytes say where each run ends; an index that many bytes into the string takes
    /// constant time.
    private mutating func appendEscapedRuns(of piece: String) {
        let utf8 = piece.utf8
        var runStart = utf8.startIndex
        var consumed = 0
        for (offset, byte) in pieceBytes.enumerated() where HTMLEscaping.needsEscaping(byte) {
            let runEnd = utf8.index(runStart, offsetBy: offset - consumed)
            text += piece[runStart..<runEnd]
            text += HTMLEscaping.replacement(for: byte)
            runStart = utf8.index(after: runEnd)
            consumed = offset + 1
        }
        text += piece[runStart...]
    }

    /// ``appendEscapingHTML(_:)`` for a piece of a few bytes, read from the string itself.
    private mutating func appendEscapingShort(_ piece: String) -> Bool {
        let utf8 = piece.utf8
        let escapedCount = utf8.reduce(0) { $0 + HTMLEscaping.escapedLength(of: $1) }
        guard escapedCount <= limit - byteCount else {
            return false
        }
        byteCount += escapedCount
        guard escapedCount != utf8.count else {
            text += piece
            return true
        }
        appendEscaped(utf8)
        return true
    }

    private mutating func appendEscaped(_ utf8: String.UTF8View) {
        var start = utf8.startIndex
        var index = start
        while index != utf8.endIndex {
            let replacement = HTMLEscaping.replacement(for: utf8[index])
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

    /// Empties ``pieceBytes``, keeping its storage for the next piece unless that piece was a large one.
    private mutating func forgetPiece() {
        guard pieceBytes.capacity <= Self.keptPieceCapacity else {
            pieceBytes = []
            return
        }
        pieceBytes.removeAll(keepingCapacity: true)
    }
}
