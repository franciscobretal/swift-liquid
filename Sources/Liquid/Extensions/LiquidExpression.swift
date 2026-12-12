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

    /// The expression's value when the template states it, a literal without filters such as `'card'`, `3`, `true`
    /// or `nil` (``LiquidValue/null``); `nil` for anything evaluated when rendering, such as a variable, a range or a
    /// literal with filters.
    ///
    /// A tag reads it when it parses to require a literal, as `render` requires its partial's name to be a quoted
    /// string, or to tell analysis what it knows before rendering:
    ///
    /// ```swift
    /// // {% component 'product-card' %}
    /// let name = try parser.parseExpression()
    /// guard case .string(let partial)? = name.literalValue else {
    ///     throw parser.syntaxError("The component's name must be a quoted string")
    /// }
    /// // partial == "product-card"
    /// ```
    public var literalValue: LiquidValue? {
        guard case .value(let value) = storage, value.filters.isEmpty, case .literal(let literal) = value.expression
        else {
            return nil
        }
        return literal
    }
}
