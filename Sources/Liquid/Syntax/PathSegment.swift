/// One step of a ``VariablePath``.
package enum PathSegment: Sendable, Hashable {
    /// A key known when parsing: `.name` or `["name"]`.
    case key(String)
    /// An integer index known when parsing: `[0]` or `[-1]`.
    case index(Int)
    /// A key or index computed when rendering: `[variable]`.
    indirect case expression(Expression)

    /// The segment for `[expression]`: string and integer literals become ``key(_:)`` and ``index(_:)``.
    init(_ expression: Expression) {
        switch expression {
        case .literal(.string(let key)): self = .key(key)
        case .literal(.int(let index)): self = .index(index)
        default: self = .expression(expression)
        }
    }
}
