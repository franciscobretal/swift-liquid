/// Elements in the order they were first inserted, each kept once.
struct UniqueList<Element: Hashable> {
    private(set) var elements: [Element] = []
    private var seen: Set<Element> = []

    mutating func insert(_ element: Element) {
        if seen.insert(element).inserted {
            elements.append(element)
        }
    }
}
