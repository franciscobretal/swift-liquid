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
        case .clause(let clause): clause.body.walkItems + clause.suffix
        }
    }

    /// The levels of nesting the renderer counts for the element's body: one for a block, two for a custom block,
    /// none for a clause, whose body takes the place of its block's.
    var nestingLevels: Int {
        guard case .node(let node) = self else {
            return 0
        }
        return node.nestingLevels
    }
}
