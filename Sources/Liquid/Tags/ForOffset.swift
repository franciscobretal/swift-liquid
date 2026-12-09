/// The `offset:` of a `for` loop.
package enum ForOffset: Sendable {
    /// An offset computed from an expression.
    case expression(Expression)
    /// `offset: continue`: start where the previous loop over the same collection stopped.
    case `continue`
}
