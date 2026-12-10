/// What Shopify does with a conformance case.
enum ConformanceExpectation: Sendable {
    /// Renders one of these outputs; the list has more than one where the output depends on the implementation, and
    /// is empty when the suite gives none, which no output passes.
    case output([String])
    /// Renders output that this regular expression finds a match in, for output such as the current year.
    case outputMatching(String)
    /// Raises an error, when parsing or when rendering; at this line when one is given.
    case error(line: Int?)
}
