/// A string key that is equal to another only when their UTF-8 bytes are, as a Ruby hash compares string keys.
///
/// Swift's `String` compares and hashes by canonical equivalence, under which a precomposed `"é"` equals `"e"`
/// followed by a combining accent; Shopify Liquid tells them apart. Canonical equivalence also costs time that grows
/// with the square of a run of combining marks, which a template or its data can make as long as it likes, so every
/// key the renderer hashes is a `ByteKey`: equality reads each byte once, and so does hashing, past a short length.
struct ByteKey: Hashable, Sendable {
    /// Text this short is hashed as `String` hashes it, whatever it holds: normalising it costs little, and two
    /// strings with the same bytes hash alike either way.
    private static let shortText = 64

    let text: String

    static func == (lhs: ByteKey, rhs: ByteKey) -> Bool {
        lhs.text.hasSameBytes(as: rhs.text)
    }

    /// Short or ASCII text as `String` hashes it, which is fastest and, for ASCII, byte for byte; any other text
    /// eight bytes at a time, with its count. Keys with the same bytes take the same branch.
    func hash(into hasher: inout Hasher) {
        guard text.utf8.count > Self.shortText, !text.isASCII else {
            hasher.combine(text)
            return
        }
        var word: UInt64 = 0
        var filled = 0
        for byte in text.utf8 {
            word = word << 8 | UInt64(byte)
            filled += 1
            if filled == 8 {
                hasher.combine(word)
                word = 0
                filled = 0
            }
        }
        hasher.combine(word)
        hasher.combine(text.utf8.count)
    }
}
