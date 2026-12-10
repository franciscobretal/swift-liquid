/// A partial that analysis could not follow, so that what it reads is missing from the analysis.
///
/// Analysis does not throw: a partial that cannot be found, loaded or parsed, whose name is computed when rendering,
/// or that lies beyond a limit, is reported here and the rest of the analysis goes on.
public struct AnalysisProblem: Sendable, Hashable {
    /// Why the partial was not followed.
    public let kind: Kind
    /// The partial's name, or `nil` when it is computed when rendering.
    public let partialName: String?
    /// The `render` or `include` tag that names the partial.
    public let location: TemplateLocation
    /// The error the ``PartialSource`` threw, or parsing the partial raised, for ``Kind/partialFailed``.
    public let error: LiquidError?
}
