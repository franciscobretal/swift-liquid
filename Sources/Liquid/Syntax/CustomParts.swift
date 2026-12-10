/// The expressions the parsers of one custom tag handed out, in order, shared by the parsers of its opening tag and
/// its clauses. They are kept in the tag's ``CustomNode`` with its bodies, so that analysis can see inside a node
/// whose type it does not know.
final class CustomParts {
    /// The offset of the tag.
    let owner: Int
    private(set) var expressions: [LiquidExpression] = []

    init(owner: Int) {
        self.owner = owner
    }

    /// Keeps an expression of `storage`, read from the markup of the tag or clause at `origin`, numbered in the
    /// order it was read, and returns it.
    func record(_ storage: LiquidExpression.Storage, origin: Int) -> LiquidExpression {
        let expression = LiquidExpression(storage: storage, index: expressions.count, owner: owner, origin: origin)
        expressions.append(expression)
        return expression
    }
}
