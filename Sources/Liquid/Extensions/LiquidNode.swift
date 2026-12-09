/// A node of the syntax tree produced by a custom tag.
///
/// Nodes are immutable and `Sendable`, because one template renders from many tasks at once. A custom node renders
/// nothing for now: the requirements through which it takes part in rendering and analysis arrive with the extension
/// API.
public protocol LiquidNode: Sendable {}
