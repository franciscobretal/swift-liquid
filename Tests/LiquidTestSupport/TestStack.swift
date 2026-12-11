import Foundation

/// The stack the stack-depth tests give the thread they parse, render or analyse on.
///
/// The sizes are what the documentation promises for an uninstrumented build. The thread sanitizer instruments every
/// function and makes its frames larger, so its job sets `LIQUID_STACK_SCALE` to the factor it needs, as the
/// sanitizer jobs set `LIQUID_TIMING_SCALE` for the tests that time renders.
public enum TestStack {
    /// `bytes`, multiplied by the factor `LIQUID_STACK_SCALE` sets.
    public static func size(_ bytes: Int) -> Int {
        bytes * scale
    }

    /// The factor `LIQUID_STACK_SCALE` sets, or 1.
    private static let scale: Int =
        ProcessInfo.processInfo.environment["LIQUID_STACK_SCALE"].flatMap(Int.init).map { max($0, 1) } ?? 1
}
