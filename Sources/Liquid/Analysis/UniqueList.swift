/// Elements in the order they were first inserted, each kept once, up to a capacity past which they are only
/// counted.
///
/// Elements are told apart by the bytes of everything they hold, not by their own `==`: they hold text from the
/// template, which `String` compares and hashes by canonical equivalence, at a cost that grows with the square of a
/// run of combining marks.
struct UniqueList<Element: UniqueKeyed> {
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

    /// Keeps `element` unless an equal one is kept, or counts it when the list is full. `name` numbers the name of
    /// the template `element`'s own location is in (``Place/name``). Ignoring the capacity keeps it however full the
    /// list is, for the one entry that must not be lost.
    mutating func insert(_ element: Element, in name: Int, ignoringCapacity: Bool = false) {
        let key = Self.key(of: element, in: name)
        guard elements.count < capacity || ignoringCapacity else {
            if !seen.contains(key) {
                omitted += 1
            }
            return
        }
        if seen.insert(key).inserted {
            elements.append(element)
        }
    }

    private static func key(of element: Element, in name: Int) -> ByteKey {
        var key = UniqueKey(name: name)
        element.write(into: &key)
        return key.byteKey
    }
}
