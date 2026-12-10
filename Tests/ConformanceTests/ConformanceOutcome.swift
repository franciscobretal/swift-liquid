/// What running a conformance case gives: its output, or the stage that failed and the error.
enum ConformanceOutcome {
    case rendered(String)
    case failed(FailureStage, any Error)

    /// The stage that failed, or `nil` when the case rendered.
    var failedStage: FailureStage? {
        guard case .failed(let stage, _) = self else {
            return nil
        }
        return stage
    }
}
