/// The work analysis has done, scored as rendering scores it, and whether it may still follow partials: within
/// ``LiquidLimits/maxRenderScore`` and ``LiquidLimits/maxRenderDuration``.
struct AnalysisBudget {
    private let maxScore: Int
    private let deadline: ContinuousClock.Instant?
    private(set) var score = 0
    /// Set once the clock passes the deadline.
    private(set) var isOutOfTime = false

    /// The points between two readings of the clock.
    private static let pointsPerClockCheck = 1_024

    init(_ limits: LiquidLimits) {
        maxScore = limits.maxRenderScore
        deadline = limits.maxRenderDuration.map { ContinuousClock.now.advanced(by: $0) }
        // Read once at the start, so that a deadline already passed stops even an analysis of fewer points than
        // pass between two readings.
        checkClock()
    }

    mutating func charge(_ points: Int) {
        let before = score
        let (sum, overflow) = score.addingReportingOverflow(points)
        score = overflow ? Int.max : sum
        if before / Self.pointsPerClockCheck != score / Self.pointsPerClockCheck {
            checkClock()
        }
    }

    /// Whether `points` more stay within the score.
    func allows(_ points: Int) -> Bool {
        let (sum, overflow) = score.addingReportingOverflow(points)
        return !overflow && sum <= maxScore
    }

    mutating func checkClock() {
        guard let deadline, !isOutOfTime else {
            return
        }
        isOutOfTime = ContinuousClock.now >= deadline
    }
}
