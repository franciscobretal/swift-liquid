/// What a ``TemplateVisitor`` wants after visiting a node.
public enum VisitAction: Sendable, Hashable {
    /// Visit the node's children, then leave it.
    case visitChildren
    /// Leave the node without visiting its children.
    case skipChildren
}
