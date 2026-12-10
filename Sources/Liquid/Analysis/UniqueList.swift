/// Elements in the order they were first inserted, each kept once, up to a capacity past which they are only
/// counted.
struct UniqueList<Element: Hashable> {
    private(set) var elements: [Element] = []
    private var seen: Set<Element> = []
    /// The most elements kept.
    let capacity: Int
    /// The elements not kept because the list was full. One found again is counted again: the list does not
    /// remember the elements it did not keep.
    private(set) var omitted = 0

    init(capacity: Int = .max) {
        self.capacity = capacity
    }

    mutating func insert(_ element: Element) {
        guard elements.count < capacity else {
            if !seen.contains(element) {
                omitted += 1
            }
            return
        }
        if seen.insert(element).inserted {
            elements.append(element)
        }
    }
}
