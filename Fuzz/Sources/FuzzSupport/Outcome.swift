import Liquid

/// What rendering or parsing gave: a result, or the `LiquidError` it threw.
public enum Outcome<Result> {
    /// The work finished with this result.
    case finished(Result)
    /// The work threw this error.
    case failed(LiquidError)

    /// The outcome of `work`, trapping on an error that is not a well-formed `LiquidError`.
    public init(_ work: () throws -> Result) {
        do {
            self = .finished(try work())
        } catch {
            self = .failed(Invariant.liquidError(error))
        }
    }

    /// The result, or `nil` when the work threw.
    public var result: Result? {
        guard case .finished(let result) = self else {
            return nil
        }
        return result
    }

    /// The error, or `nil` when the work finished.
    public var error: LiquidError? {
        guard case .failed(let error) = self else {
            return nil
        }
        return error
    }

    /// The limit the work breached, or `nil`.
    public var breachedLimit: LimitKind? {
        guard case .limitExceeded(let kind) = error?.kind else {
            return nil
        }
        return kind
    }
}

extension Outcome: Equatable where Result: Equatable {}
