/// Which of the ``LiquidLimits`` a template breached.
///
/// New cases may be added in 0.x releases: a `switch` over this enum outside the library needs a `default` branch.
public enum LimitKind: String, Sendable, Hashable, CaseIterable {
    /// ``LiquidLimits/maxSourceBytes``.
    case sourceBytes
    /// ``LiquidLimits/maxParseDepth``.
    case parseDepth
    /// ``LiquidLimits/maxPartialDepth``.
    case partialDepth
    /// ``LiquidLimits/maxLoopIterations``.
    case loopIterations
    /// ``LiquidLimits/maxRenderScore``.
    case renderScore
    /// ``LiquidLimits/maxOutputBytes``.
    case outputBytes
    /// ``LiquidLimits/maxAssignBytes``.
    case assignBytes
    /// ``LiquidLimits/maxRenderDuration`` or ``RenderOptions/deadline``.
    case deadline
}
