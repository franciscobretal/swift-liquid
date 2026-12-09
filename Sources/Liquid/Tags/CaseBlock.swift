/// A block of a ``CaseNode``.
package enum CaseBlock: Sendable {
    /// `{% when a, b or c %}`: renders when the subject equals any value.
    case when([Expression], body: [Node])
    /// `{% else %}`.
    case otherwise([Node])
}
