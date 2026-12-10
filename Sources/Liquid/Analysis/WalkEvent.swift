/// What a ``SyntaxWalker`` reached.
enum WalkEvent {
    /// A node, before its children.
    case enter(SyntaxNode)
    /// A node, after its children.
    case leave(SyntaxNode)
    /// A scope change or custom node's request, in the template numbered `template` in the walker.
    case action(AnalysisAction, template: Int)
}
