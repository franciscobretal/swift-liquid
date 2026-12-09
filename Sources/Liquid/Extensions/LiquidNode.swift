/// A node of the syntax tree produced by a custom tag.
///
/// Nodes are immutable and `Sendable`, because one template renders from many tasks at once. Rendering and analysis
/// requirements are added with the renderer and the analyzer.
public protocol LiquidNode: Sendable {}
