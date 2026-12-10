import Liquid

extension LiquidLimits {
    /// The default limits without a deadline, so that a test that runs work to a limit fails the same way however
    /// slow the build or the machine: in a debug build, or under a sanitizer, the default deadline could otherwise
    /// end it first.
    public static let untimed = LiquidLimits(maxRenderDuration: nil)
}
