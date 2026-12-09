/// An operator and the comparison after it in a ``Condition``.
package struct ConditionLink: Sendable, Hashable {
    /// `and` or `or`.
    package let logicalOperator: LogicalOperator
    /// The comparison on the operator's right.
    package let comparison: Comparison
}
