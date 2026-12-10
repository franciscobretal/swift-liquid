/// The expressions the parsers of one custom tag handed out, in order, shared by the parsers of its opening tag and
/// its clauses. They are kept in the tag's ``CustomNode`` with its bodies, so that analysis can see inside a node
/// whose type it does not know.
final class CustomParts {
    private(set) var expressions: [LiquidExpression] = []

    /// Keeps `expression` and returns it.
    func record(_ expression: LiquidExpression) -> LiquidExpression {
        expressions.append(expression)
        return expression
    }
}
