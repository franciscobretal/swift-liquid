extension AnalysisProblem {
    /// Why analysis did not follow a partial.
    ///
    /// New cases may be added in 0.x releases: a `switch` over this enum outside the library needs a `default`
    /// branch.
    public enum Kind: Sendable, Hashable {
        /// The environment has no ``PartialSource``, or it has no partial of that name.
        case partialNotFound
        /// The ``PartialSource`` threw, or the partial's source does not parse; ``AnalysisProblem/error`` says how.
        case partialFailed
        /// `include` computes the partial's name when rendering, so analysis cannot know which partial it is.
        case dynamicPartialName
        /// Following the partial would pass a limit: ``LimitKind/partialDepth`` when partials nest deeper than
        /// ``LiquidLimits/maxPartialDepth``, ``LimitKind/renderScore`` when analysis has done as much work as
        /// ``LiquidLimits/maxRenderScore`` allows a render.
        case limitExceeded(LimitKind)
    }
}
