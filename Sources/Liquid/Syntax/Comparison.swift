/// One comparison in a ``Condition``.
package enum Comparison: Sendable, Hashable {
    /// A single value, tested for truthiness.
    case value(Expression)
    /// Two values compared with an operator.
    case binary(Expression, ComparisonOperator, Expression)
}
