/// The name of a partial.
package enum PartialName: Sendable, Hashable {
    /// A quoted name, known when parsing.
    case literal(String)
    /// A name computed when rendering, which only `include` allows.
    case dynamic(Expression)
}
