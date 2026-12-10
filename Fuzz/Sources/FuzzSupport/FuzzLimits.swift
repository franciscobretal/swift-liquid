import Liquid

/// Limits small enough that a fuzzer reaches each of them often, and looser copies to compare against.
public enum FuzzLimits {
    /// Tight limits chosen by the input's next bytes. Parse limits are kept at their defaults' order of magnitude so
    /// most inputs parse; render limits are small so most renders end quickly, many of them at a limit.
    public static func tight(_ input: inout FuzzInput) -> LiquidLimits {
        LiquidLimits(
            maxSourceBytes: input.pick([1 << 16, 4_096, 256]),
            maxParseDepth: input.pick([100, 128, 8, 1, 0, 1_000]),
            maxPartialDepth: input.pick([4, 1, 0, 32]),
            maxLoopIterations: input.pick([2_000, 50, 0, 20_000]),
            maxRenderScore: input.pick([50_000, 2_000, 200_000, 0]),
            maxOutputBytes: input.pick([16_384, 64, 0, 200_000]),
            maxAssignBytes: input.pick([16_384, 256, 0, 100_000]), maxRenderDuration: nil)
    }

    /// The default limits, with a tenth of the default render score so an input that spends it all takes a fraction
    /// of a second under the sanitizers, and no deadline, so that a render ends the same way however slow the build.
    /// Every other render limit is as high as a host's, so large data reaches work the tight limits stop first.
    public static let defaults = LiquidLimits(
        maxRenderScore: LiquidLimits.default.maxRenderScore / 10, maxRenderDuration: nil)

    /// ``defaults`` one input in eight, and tight limits the rest of the time.
    public static func chosen(_ input: inout FuzzInput) -> LiquidLimits {
        input.byte() % 8 == 0 ? defaults : tight(&input)
    }

    /// `limits` with every render limit `factor` times higher, and the parse limits unchanged, so a template parses
    /// the same way under both.
    public static func loosened(_ limits: LiquidLimits, by factor: Int = 4) -> LiquidLimits {
        var loose = limits
        loose.maxPartialDepth = scaled(limits.maxPartialDepth, factor)
        loose.maxLoopIterations = scaled(limits.maxLoopIterations, factor)
        loose.maxRenderScore = scaled(limits.maxRenderScore, factor)
        loose.maxOutputBytes = scaled(limits.maxOutputBytes, factor)
        loose.maxAssignBytes = scaled(limits.maxAssignBytes, factor)
        return loose
    }

    private static func scaled(_ value: Int, _ factor: Int) -> Int {
        max(value, 1) * factor
    }
}
