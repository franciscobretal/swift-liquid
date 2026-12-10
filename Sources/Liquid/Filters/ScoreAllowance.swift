/// What is left of the render's score and time when a standard filter is called, so that a filter that reads many
/// drops is stopped as it reads them, not only once it returns.
struct ScoreAllowance: Sendable {
    /// The points of render score left; a filter outside a render has no limit.
    var remainingScore = Int.max
    /// When the render must end, if it has a deadline.
    var deadline: ContinuousClock.Instant?
}
