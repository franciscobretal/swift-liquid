/// Walks the syntax tree of a template, for checks a host writes itself.
///
/// ``Template/walk(_:)`` calls ``visit(_:)`` for each node in source order, then visits the node's children, then
/// calls ``leave(_:)``. Both have defaults, so a visitor implements only what it needs:
///
/// ```swift
/// struct DeprecatedTagFinder: TemplateVisitor {
///     var found: [TemplateLocation] = []
///
///     mutating func visit(_ node: SyntaxNode) -> VisitAction {
///         if node.kind == .tag, node.name == "include" {
///             found.append(node.location)
///         }
///         return .visitChildren
///     }
/// }
///
/// var finder = DeprecatedTagFinder()
/// try Environment().parse("{% if user %}{% include 'greeting' %}{% endif %}").walk(&finder)
/// // finder.found.map(\.column) == [14]
/// ```
///
/// A walk sees the template as it was parsed. It does not follow partials, and it does not know scopes:
/// ``Template/analyze(followingPartials:)`` does both.
public protocol TemplateVisitor {
    /// Called for a node before its children. The default visits them.
    ///
    /// - Parameter node: The node.
    /// - Returns: Whether to visit the node's children.
    mutating func visit(_ node: SyntaxNode) -> VisitAction

    /// Called for a node after its children, or after the node when they were skipped. The default does nothing.
    ///
    /// - Parameter node: The node.
    mutating func leave(_ node: SyntaxNode)
}

extension TemplateVisitor {
    /// Visits the node's children.
    ///
    /// - Parameter node: The node.
    /// - Returns: ``VisitAction/visitChildren``.
    public mutating func visit(_ node: SyntaxNode) -> VisitAction {
        .visitChildren
    }

    /// Does nothing.
    ///
    /// - Parameter node: The node.
    public mutating func leave(_ node: SyntaxNode) {}
}
