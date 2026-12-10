/// One step of a ``VariablePath``.
package enum PathSegment: Sendable, Hashable {
    /// A key known when parsing: `.name` or `["name"]`.
    case key(Name)
    /// `.size`, `.first` or `.last`: a key that, as in Shopify, falls back to the command of that name when the
    /// value has no such key. `["size"]` is a plain ``key(_:)``.
    case command(Name)
    /// An integer index known when parsing: `[0]` or `[-1]`.
    case index(Int)
    /// A key or index computed when rendering: `[variable]`.
    indirect case expression(Expression)

    /// The segment for `.name`: a ``command(_:)`` for `size`, `first` and `last`, otherwise a ``key(_:)``.
    static func dot(_ name: String) -> PathSegment {
        switch name {
        case "size", "first", "last": .command(Name(name))
        default: .key(Name(name))
        }
    }

    /// The segment for `[expression]`: string and integer literals become ``key(_:)`` and ``index(_:)``.
    init(_ expression: Expression) {
        switch expression {
        case .literal(.string(let key)): self = .key(Name(key))
        case .literal(.int(let index)): self = .index(index)
        default: self = .expression(expression)
        }
    }
}
