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
    /// The most bytes of storage the scratch a piece's bytes are copied to keeps between writes.
    private static let keptScratchCapacity = 16_384
    /// The longest piece, in bytes, escaped without copying its bytes out: what a string holds inline on a 64-bit
    /// platform.
    private static let shortPiece = HTMLEscaping.inlineBytes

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
    ///
    /// Reading a string a byte at a time costs far more than reading an array, and copying the bytes out is one
    /// `memcpy`, which pays for itself on all but short text. They are copied to `scratch`, which the renderer owns
    /// and hands to every buffer it writes to; it is empty between writes, and keeps its storage from one to the
    /// next. Escaped text is never shorter than the piece, so a piece that does not fit as it is, is refused before
    /// its bytes are copied.
    mutating func appendEscapingHTML(_ piece: String, scratch: inout [UInt8]) -> Bool {
        let count = piece.utf8.count
        guard count <= limit - byteCount else {
            return false
        }
        guard count > Self.shortPiece else {
            return appendEscapingShort(piece)
        }
        scratch.append(contentsOf: piece.utf8)
        defer { Self.empty(&scratch) }
        let escapedCount = HTMLEscaping.escapedLength(of: scratch)
        guard escapedCount <= limit - byteCount else {
            return false
        }
        byteCount += escapedCount
        guard escapedCount != count else {
            text += piece
            return true
        }
        HTMLEscaping.append(piece, whoseBytesAre: &scratch, escapedTo: &text)
        return true
    }

    /// ``appendEscapingHTML(_:scratch:)`` for a piece of a few bytes, read from the string itself.
    private mutating func appendEscapingShort(_ piece: String) -> Bool {
        let utf8 = piece.utf8
        let escapedCount = HTMLEscaping.escapedLength(of: utf8)
        guard escapedCount <= limit - byteCount else {
            return false
        }
        byteCount += escapedCount
        guard escapedCount != utf8.count else {
            text += piece
            return true
        }
        HTMLEscaping.append(utf8, escapedTo: &text)
        return true
    }

    /// Empties `scratch`, keeping its storage for the next piece unless that piece was a large one.
    private static func empty(_ scratch: inout [UInt8]) {
        guard scratch.capacity <= keptScratchCapacity else {
            scratch = []
            return
        }
        scratch.removeAll(keepingCapacity: true)
    }
}
