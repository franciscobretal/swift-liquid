import Foundation

/// The CPU time work takes, to check that the render score bounds it.
enum WorkTime {
    /// The CPU time this thread spends on `work`, in seconds.
    static func measure(_ work: () -> Void) -> Double {
        let start = now()
        work()
        return now() - start
    }

    /// The most CPU time a render limited to `score` points may take: about ten times what a point takes in a
    /// release build, for the sanitizers and coverage a fuzzer is built with, and a second for everything a point
    /// does not count, such as building the data and parsing.
    static func bound(score: Int) -> Double {
        secondsPerPoint * Double(score) + 1
    }

    private static let secondsPerPoint = 2e-6

    private static func now() -> Double {
        var time = timespec()
        clock_gettime(CLOCK_THREAD_CPUTIME_ID, &time)
        return Double(time.tv_sec) + Double(time.tv_nsec) / 1e9
    }
}
