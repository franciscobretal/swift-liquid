/// A clause of a block, such as `elsif`, `when` or a custom block's clause, with the body that follows it.
struct SyntaxClause: Sendable {
    let name: String
    let sourceOffset: Int
    let expressions: [ExpressionSource]
    let body: [Node]
    /// What analysis does after the body, which a public walk skips.
    var suffix: [WalkItem] = [.action(.endBranch)]
}
