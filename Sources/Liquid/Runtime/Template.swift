/// A parsed template: immutable, `Sendable`, and safe to share between any number of tasks.
///
/// Make one with ``Environment/parse(_:name:)``. Parse each source once and keep the template: it holds the syntax
/// tree, so using it again costs no parsing. Rendering is not built yet.
public struct Template: Sendable {
    /// The name the template was parsed with, used in error locations.
    public let name: String
    /// The problems recovered from in ``SyntaxMode/warn``, in source order. Empty in the other modes.
    ///
    /// At most the first 100 are kept, so that a template cannot make the parser store one warning per tag;
    /// ``omittedWarningCount`` counts the rest.
    public let warnings: [LiquidError]
    /// How many warnings were recorded after the first 100 and not kept in ``warnings``.
    public let omittedWarningCount: Int
    /// The root of the syntax tree.
    package let nodes: [Node]

    init(name: String, nodes: [Node], warnings: [LiquidError], omittedWarningCount: Int) {
        self.name = name
        self.nodes = nodes
        self.warnings = warnings
        self.omittedWarningCount = omittedWarningCount
    }
}
