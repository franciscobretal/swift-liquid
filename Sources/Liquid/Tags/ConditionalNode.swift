/// `if` or `unless`, with its `elsif` and `else` branches.
package struct ConditionalNode: Sendable {
    /// The branches in source order. The first whose condition holds renders; a branch without a condition is an
    /// `else` and always holds. For `unless`, the first branch's condition is negated.
    package let branches: [ConditionalBranch]
    /// The offset of the tag.
    package let sourceOffset: Int
}
