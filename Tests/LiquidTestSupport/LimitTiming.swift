import Foundation

/// How long a render that the default limits stop may take in the tests.
///
/// The documented bound is a fraction of a second in a release build; debug builds, coverage instrumentation and
/// tests running in parallel are several times slower, so the tests allow more, while still failing on a render that
/// takes the seconds an unscored cost would. Sanitizers slow the code further: the sanitizer jobs set
/// `LIQUID_TIMING_SCALE` to the factor they need.
public enum LimitTiming {
    #if DEBUG
        /// Seconds, in a debug build.
        public static let budget: Double = 6 * scale
    #else
        /// Seconds, in a release build.
        public static let budget: Double = 1.5 * scale
    #endif

    #if DEBUG
        /// Seconds for a render whose work is mostly reading or writing text, which a debug build slows several
        /// times more than walking nodes.
        public static let textBudget: Double = 3 * budget
    #else
        /// Seconds for a render whose work is mostly reading or writing text, the same as ``budget`` in a release
        /// build.
        public static let textBudget: Double = budget
    #endif

    /// Whether a render stopped at the default limits is held to ``budget``: in a release build, where the budget is
    /// what the documentation promises, or when `LIQUID_CHECK_TIMING` is set. A debug build is several times slower
    /// at the work the score counts and, under load, too uneven to time; it checks the error and the score instead.
    #if DEBUG
        /// In a debug build, only when `LIQUID_CHECK_TIMING` is set.
        public static let checksDefaultLimitTime = ProcessInfo.processInfo.environment["LIQUID_CHECK_TIMING"] != nil
    #else
        /// Always, in a release build.
        public static let checksDefaultLimitTime = true
    #endif

    /// The factor `LIQUID_TIMING_SCALE` sets, or 1.
    private static let scale: Double =
        ProcessInfo.processInfo.environment["LIQUID_TIMING_SCALE"].flatMap(Double.init).map { max($0, 1) } ?? 1
}
