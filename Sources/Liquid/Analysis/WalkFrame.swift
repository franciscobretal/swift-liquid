/// A list of items a ``SyntaxWalker`` is going through, and the node to leave when it is done.
struct WalkFrame {
    /// The node whose children these are, or `nil` for a list pushed on its own, such as a partial's nodes.
    let node: SyntaxNode?
    let items: [WalkItem]
    /// The template the items belong to, numbered in the walker.
    let template: Int
    var position = 0
}
