/// What a ``SyntaxNode`` stands for: a node of the tree, or a clause of a block.
enum SyntaxElement: Sendable {
    case node(Node)
    case clause(SyntaxClause)

    var sourceOffset: Int {
        switch self {
        case .node(let node): node.sourceOffset
        case .clause(let clause): clause.sourceOffset
        }
    }

    var expressions: [ExpressionSource] {
        switch self {
        case .node(let node): node.expressions
        case .clause(let clause): clause.expressions
        }
    }

    /// What a walk visits after the element: its nodes and clauses, and the scope changes analysis makes between
    /// them, which a public walk skips.
    var children: [WalkItem] {
        switch self {
        case .node(let node): node.children
        case .clause(let clause): clause.body.map { .element(.node($0)) }
        }
    }
}
