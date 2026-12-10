/// An expression a custom tag parsed from its markup with a ``TagParser``, evaluated when the tag renders with
/// ``RenderContext/evaluate(_:)``.
///
/// Filters in it were resolved when it was parsed, as in the rest of the template. An expression is an immutable
/// `Sendable` value: keep it in the tag's node.
public struct LiquidExpression: Sendable {
    /// What the expression evaluates.
    enum Storage: Sendable {
        /// A value and its filters, such as `product.title | upcase`.
        case value(FilteredExpression)
        /// A condition such as `a > 1 and b`, which evaluates to a boolean.
        case condition(Condition)
    }

    let storage: Storage
    /// The expression's position among those its tag's parsers returned, which analysis uses to tell which ones a
    /// node's ``LiquidNode/analyze(into:)`` read.
    let index: Int
    /// The identity of the tag whose parsers returned it, which tells analysis it belongs to the node.
    let owner: PartOwner
    /// The offset of the tag or clause whose markup it was read from, where analysis locates it.
    let origin: Int
}
