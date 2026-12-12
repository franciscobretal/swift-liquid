extension AnalysisProblem {
    /// Why analysis did not follow a partial, or stopped.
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
        /// Rendering would refuse this `include`: the environment does not allow `include`
        /// (``Environment/allowsInclude``), or it is inside a partial that `render` entered. The partial source is
        /// not asked for it.
        case includeNotAllowed
        /// Following the partial would pass a limit:
        ///
        /// - ``LimitKind/partialDepth`` when partials nest deeper than ``LiquidLimits/maxPartialDepth``, or partials
        ///   and their blocks nest deeper than rendering allows;
        /// - ``LimitKind/renderScore`` when analysis has done as much work as ``LiquidLimits/maxRenderScore``
        ///   allows a render;
        /// - ``LimitKind/deadline`` when analysis has run for ``LiquidLimits/maxRenderDuration``; analysis then
        ///   also stops, at the next node (``stopped(_:)``).
        case limitExceeded(LimitKind)
        /// Analysis stopped at this problem's location, in the template or in a partial, and analysed nothing from
        /// there on. The limit is ``LimitKind/deadline``: analysis had run for ``LiquidLimits/maxRenderDuration``.
        ///
        /// It is always the last problem, with no ``AnalysisProblem/partialName``, and it is listed even when
        /// ``TemplateAnalysis/problems`` already holds 100 others.
        case stopped(LimitKind)
    }
}
