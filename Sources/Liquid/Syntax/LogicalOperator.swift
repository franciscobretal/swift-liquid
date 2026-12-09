/// `and` or `or` in a ``Condition``.
package enum LogicalOperator: Sendable, Hashable {
    /// Both sides must be truthy.
    case and
    /// Either side must be truthy.
    case or
}
