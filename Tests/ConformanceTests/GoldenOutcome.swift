/// What running a Golden Liquid test gives: its output, or the stage that failed and the error.
enum GoldenOutcome {
    case rendered(String)
    case failed(GoldenStage, any Error)

    /// The stage that failed, or `nil` when the test rendered.
    var failedStage: GoldenStage? {
        guard case .failed(let stage, _) = self else {
            return nil
        }
        return stage
    }
}
