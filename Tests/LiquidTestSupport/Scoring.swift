import Liquid

/// Measures what renders score, from outside, by the smallest ``LiquidLimits/maxRenderScore`` they finish within.
public enum Scoring {
    /// The smallest render score limit under which `source` renders with `globals` in an environment with `limits`
    /// and `partials`, or `nil` when it fails at `upperBound` too.
    public static func score(
        of source: String, _ globals: [String: LiquidValue] = [:], limits: LiquidLimits = .default,
        partials: [String: String] = [:], upperBound: Int = 1 << 24
    ) -> Int? {
        func renders(within score: Int) -> Bool {
            var bounded = limits
            bounded.maxRenderScore = score
            let environment = Rendering.environment(limits: bounded, partials: partials)
            return (try? Rendering.render(source, globals, in: environment)) != nil
        }
        guard renders(within: upperBound) else {
            return nil
        }
        var (low, high) = (-1, upperBound)
        while high - low > 1 {
            let middle = low + (high - low) / 2
            if renders(within: middle) {
                high = middle
            } else {
                low = middle
            }
        }
        return high
    }
}
