/// A partial that analysis could not follow, or the place where it stopped, so that what it reads is missing from
/// the analysis.
///
/// Analysis does not throw: a partial that cannot be found, loaded or parsed, whose name is computed when rendering,
/// or that lies beyond a limit, is reported here and the rest of the analysis goes on. Once analysis has run for
/// ``LiquidLimits/maxRenderDuration`` it goes no further: the last problem is then ``Kind/limitExceeded(_:)`` with
/// ``LimitKind/deadline`` and no ``partialName``, located at the first node it did not analyse.
public struct AnalysisProblem: Sendable, Hashable {
    /// Why the partial was not followed.
    public let kind: Kind
    /// The partial's name, or `nil` when it is computed when rendering or when analysis stopped at the deadline.
    public let partialName: String?
    /// The `render` or `include` tag that names the partial, or the node where analysis stopped at the deadline.
    public let location: TemplateLocation
    /// The error the ``PartialSource`` threw, or parsing the partial raised, for ``Kind/partialFailed``.
    public let error: LiquidError?
}

extension AnalysisProblem: UniqueKeyed {
    func write(into key: inout UniqueKey) {
        switch kind {
        case .partialNotFound: key.tag("n")
        case .partialFailed: key.tag("f")
        case .dynamicPartialName: key.tag("d")
        case .includeNotAllowed: key.tag("i")
        case .limitExceeded(let limit):
            key.tag("l")
            key.write(limit.rawValue)
        }
        key.write(partialName)
        key.write(location)
        key.write(error)
    }
}
