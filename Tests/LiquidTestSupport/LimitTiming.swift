/// How long a render that the default limits stop may take in the tests.
///
/// The documented bound is a fraction of a second in a release build; debug builds, coverage instrumentation and
/// tests running in parallel are several times slower, so the tests allow more, while still failing on a render that
/// takes the seconds an unscored cost would.
public enum LimitTiming {
    #if DEBUG
        /// Seconds, in a debug build.
        public static let budget: Double = 6
    #else
        /// Seconds, in a release build.
        public static let budget: Double = 1.5
    #endif
}
