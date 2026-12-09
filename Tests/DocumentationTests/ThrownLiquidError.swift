import Liquid
import Testing

/// The `LiquidError` that `body` throws, recording a test issue when it throws something else or nothing.
///
/// From Swift 6.1, `#expect(throws:)` returns the error it caught. Swift 6.0, the oldest toolchain the package
/// supports, returns nothing, so the samples that inspect an error read it through this function instead.
func thrownLiquidError<Result>(
    sourceLocation: SourceLocation = #_sourceLocation,
    _ body: () throws -> Result
) -> LiquidError? {
    do {
        _ = try body()
    } catch let error as LiquidError {
        return error
    } catch {
        Issue.record("Expected a LiquidError, but \(error) was thrown", sourceLocation: sourceLocation)
        return nil
    }
    Issue.record("Expected a LiquidError, but nothing was thrown", sourceLocation: sourceLocation)
    return nil
}
