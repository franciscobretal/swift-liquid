/// How rendering a node ends: normally, or with `break` or `continue` travelling up to the innermost loop.
///
/// It is returned rather than thrown, because throwing is for failures only.
enum RenderSignal {
    /// Rendering goes on with the next node.
    case normal
    /// `{% break %}`: the innermost loop stops.
    case `break`
    /// `{% continue %}`: the innermost loop moves to its next element.
    case `continue`
}
