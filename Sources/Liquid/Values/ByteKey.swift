/// A string key that is equal to another only when their UTF-8 bytes are, as a Ruby hash compares string keys.
///
/// Swift's `String` compares and hashes by canonical equivalence, under which a precomposed `"é"` equals `"e"`
/// followed by a combining accent; Shopify Liquid tells them apart. Canonical equivalence also costs time that grows
/// with the square of a run of combining marks, which a template or its data can make as long as it likes, so every
/// key the renderer hashes is a `ByteKey`: equality and hashing read each byte once.
struct ByteKey: Hashable, Sendable {
    let text: String

    static func == (lhs: ByteKey, rhs: ByteKey) -> Bool {
        lhs.text.hasSameBytes(as: rhs.text)
    }

    /// Hashes the UTF-8 bytes: ASCII text as `String` hashes it, which is byte for byte and fastest, and any other
    /// text eight bytes at a time, with its count. Equal keys hold the same bytes, so they take the same branch.
    func hash(into hasher: inout Hasher) {
        guard !text.isASCII else {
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
