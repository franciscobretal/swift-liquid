/// A string key that is equal to another only when their UTF-8 bytes are, as a Ruby hash compares string keys.
///
/// Swift's `String` compares by canonical equivalence, under which a precomposed `"é"` equals `"e"` followed by a
/// combining accent; Shopify Liquid tells them apart.
struct ByteKey: Hashable, Sendable {
    let text: String

    static func == (lhs: ByteKey, rhs: ByteKey) -> Bool {
        lhs.text.utf8.count == rhs.text.utf8.count && lhs.text.utf8.elementsEqual(rhs.text.utf8)
    }

    /// Hashes as `String` does, in one pass over its storage: strings with the same bytes are equal strings, so
    /// they hash alike, and canonically equivalent keys only collide.
    func hash(into hasher: inout Hasher) {
        hasher.combine(text)
    }
}
