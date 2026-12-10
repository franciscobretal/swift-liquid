/// A variable a template reads, where it reads it, and whether the value comes from the host.
public struct VariableReference: Sendable, Hashable {
    /// What is read, such as `article.title`.
    public let lookup: VariableLookup
    /// Whether the variable is a global: one the host passes to ``Template/render(_:)``, rather than one the
    /// template sets itself before this read with `assign`, `capture`, a loop, a counter or a partial's arguments.
    ///
    /// A lookup whose variable is computed when rendering, as in `[name]`, may read a global, so it counts as one.
    public let isGlobal: Bool
    /// The tag or output that reads the variable.
    public let location: TemplateLocation
}
