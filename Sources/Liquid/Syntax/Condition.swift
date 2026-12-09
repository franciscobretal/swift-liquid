/// The condition of `if`, `elsif` and `unless`: comparisons joined by `and` and `or`.
///
/// The operators are right-associative with no precedence between them, as in Shopify: `a or b and c` is
/// `a or (b and c)`, and `a and b or c` is `a and (b or c)`. The chain is kept flat so that evaluating it never
/// recurses: from the left, `and` stops at a false comparison and `or` at a true one.
package struct Condition: Sendable, Hashable {
    /// The first comparison.
    package let first: Comparison
    /// The operators and comparisons that follow, in order.
    package let rest: [ConditionLink]
}
