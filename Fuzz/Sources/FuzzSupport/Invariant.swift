import Liquid

/// Stops the fuzzer on a broken promise, so libFuzzer saves the input that broke it.
public enum Invariant {
    /// Traps with `message` unless `condition` holds.
    ///
    /// A broken invariant is a finding, not an error the harness can recover from: trapping is how libFuzzer learns
    /// of it, and how a replay reports it.
    public static func check(
        _ condition: @autoclosure () -> Bool, _ message: @autoclosure () -> String, file: StaticString = #file,
        line: UInt = #line
    ) {
        guard condition() else {
            fatalError("invariant broken: \(message())", file: file, line: line)
        }
    }

    /// The `LiquidError` `error` is, trapping when it is any other error or its location is malformed: lines and
    /// columns count from 1 and offsets from 0.
    public static func liquidError(_ error: any Error, file: StaticString = #file, line: UInt = #line)
        -> LiquidError
    {
        guard let error = error as? LiquidError else {
            fatalError("a foreign error escaped: \(error)", file: file, line: line)
        }
        if let location = error.location {
            check(
                location.line >= 1 && location.column >= 1 && location.offset >= 0, "bad location in \(error)",
                file: file, line: line)
        }
        check(!error.message.isEmpty, "an error without a message: \(error)", file: file, line: line)
        return error
    }
}
