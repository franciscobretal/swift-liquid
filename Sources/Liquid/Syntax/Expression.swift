/// An expression: what a tag or output evaluates before filters apply.
package enum Expression: Sendable, Hashable {
    /// A literal value: a string, number, `true`, `false` or `nil`.
    case literal(LiquidValue)
    /// The `empty` literal, which compares equal to empty strings, arrays and objects.
    case empty
    /// The `blank` literal, which also compares equal to `nil`, `false` and whitespace-only strings.
    case blank
    /// A range `(lower..upper)`, whose bounds are evaluated when it is.
    indirect case range(lower: Expression, upper: Expression)
    /// A variable path such as `article.images[0].src`.
    case path(VariablePath)
}
