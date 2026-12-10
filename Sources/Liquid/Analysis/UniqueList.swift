/// Elements in the order they were first inserted, each kept once, up to a capacity past which they are only
/// counted.
///
/// Elements are told apart by the bytes of everything they hold, not by their own `==`: they hold text from the
/// template, which `String` compares and hashes by canonical equivalence, at a cost that grows with the square of a
/// run of combining marks.
struct UniqueList<Element> {
    private(set) var elements: [Element] = []
    private var seen: Set<ByteKey> = []
    /// The most elements kept.
    let capacity: Int
    /// The elements not kept because the list was full. One found again is counted again: the list does not
    /// remember the elements it did not keep.
    private(set) var omitted = 0

    init(capacity: Int = .max) {
        self.capacity = capacity
    }

    mutating func insert(_ element: Element) {
        let key = Self.key(of: element)
        guard elements.count < capacity else {
            if !seen.contains(key) {
                omitted += 1
            }
            return
        }
        if seen.insert(key).inserted {
            elements.append(element)
        }
    }

    /// Every part of `element`, its strings quoted, as `dump` writes it.
    private static func key(of element: Element) -> ByteKey {
        var text = ""
        dump(element, to: &text)
        return ByteKey(text: text)
    }
}
