import Liquid

/// Checks that work grows linearly with input, without depending on how fast the machine is.
public enum Scaling {
    /// The best times of `small` and `large` over `runs` attempts, measured alternately.
    ///
    /// Alternating the two means a burst of load from other tests running in parallel slows both sides of the
    /// comparison, instead of only whichever one happened to run during it.
    public static func bestTimes(
        runs: Int = 7, small: () -> Void, large: () -> Void
    ) -> (small: Duration, large: Duration) {
        let clock = ContinuousClock()
        let pairs = (0..<runs).map { _ in (clock.measure(small), clock.measure(large)) }
        return (pairs.map(\.0).min() ?? .zero, pairs.map(\.1).min() ?? .zero)
    }

    /// How many times longer parsing `make(base * factor)` takes than parsing `make(base)` in `environment`.
    ///
    /// Linear work grows about `factor` times; quadratic work grows about `factor * factor` times. Comparing the
    /// growth instead of absolute times keeps the check stable on slow and busy machines.
    public static func parseGrowth(
        base: Int,
        factor: Int = 8,
        in environment: Environment,
        _ make: (Int) -> String
    ) -> Double {
        let small = make(base)
        let large = make(base * factor)
        let times = bestTimes(
            small: { _ = try? environment.parse(small) },
            large: { _ = try? environment.parse(large) })
        return times.large / max(times.small, .microseconds(200))
    }
}
