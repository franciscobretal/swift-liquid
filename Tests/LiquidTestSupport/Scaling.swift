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

    /// How many times longer the work `prepare(base * factor)` returns takes than the work `prepare(base)` returns.
    ///
    /// `prepare` builds the input of a size outside the measurement and returns the work to time. Linear work grows
    /// about `factor` times; quadratic work grows about `factor * factor` times. Comparing the growth instead of
    /// absolute times keeps the check stable on slow and busy machines.
    public static func growth(base: Int, factor: Int = 8, _ prepare: (Int) -> () -> Void) -> Double {
        let times = bestTimes(small: prepare(base), large: prepare(base * factor))
        return times.large / max(times.small, .microseconds(200))
    }

    /// How many times longer parsing `make(base * factor)` takes than parsing `make(base)` in `environment`.
    public static func parseGrowth(
        base: Int,
        factor: Int = 8,
        in environment: Environment,
        _ make: (Int) -> String
    ) -> Double {
        growth(base: base, factor: factor) { size in
            let source = make(size)
            return { _ = try? environment.parse(source) }
        }
    }

    /// The least of up to `attempts` measurements, stopping at the first below `bound`.
    ///
    /// A burst of load from other tests can distort one measurement; work that really grows too fast breaches the
    /// bound on every attempt.
    public static func leastGrowth(attempts: Int = 3, below bound: Double, _ measure: () -> Double) -> Double {
        var growth = measure()
        for _ in 1..<max(1, attempts) where growth >= bound {
            growth = min(growth, measure())
        }
        return growth
    }
}
