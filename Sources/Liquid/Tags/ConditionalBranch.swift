/// One branch of a ``ConditionalNode``.
package struct ConditionalBranch: Sendable {
    /// The condition, or `nil` for `else`.
    package let condition: Condition?
    /// What renders when the branch is taken.
    package let body: [Node]
    /// The offset of the branch's tag.
    package let sourceOffset: Int
}
