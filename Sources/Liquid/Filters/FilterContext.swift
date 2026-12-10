/// What a filter can read from the render it runs in.
///
/// The renderer passes one to every filter call. A filter that builds a value whose size depends on its input checks
/// that size against ``limits`` before it allocates, so a template cannot make it build more than
/// ``LiquidLimits/maxAssignBytes`` allows. Filters that work with dates read ``now`` and ``utcOffset`` rather than the
/// system clock, so a render is reproducible. Filters that combine text, such as `append` and `join`, read
/// ``outputEscaping`` to keep safe HTML safe without letting plain text through unescaped (see <doc:Filters>).
///
/// Build one yourself to call a filter's ``Filter/function`` directly, in a test for example:
///
/// ```swift
/// let shout = Filter(name: "shout") { input, _ in input }
/// let context = FilterContext(now: 1_700_000_000)
/// let shouted = try shout.function("hello", FilterArguments(), context)
/// ```
public struct FilterContext: Sendable {
    /// The limits of the render the filter runs in, with any per-render overrides applied.
    public let limits: LiquidLimits
    /// The moment `"now"` and `"today"` stand for, in seconds since 1970-01-01T00:00:00Z.
    public let now: Double
    /// The offset from UTC that dates are shown in, in seconds east of UTC.
    public let utcOffset: Int
    /// How the render escapes output: the environment's ``Environment/outputEscaping``.
    public let outputEscaping: OutputEscaping

    /// Creates a context.
    ///
    /// - Parameters:
    ///   - limits: The limits the filter must stay within.
    ///   - now: The moment `"now"` stands for, in seconds since 1970-01-01T00:00:00Z. The Unix epoch by default; a
    ///     render passes the moment it started, or the one its host chose.
    ///   - utcOffset: The offset from UTC that dates are shown in, in seconds east of UTC. UTC by default.
    ///   - outputEscaping: How the render escapes output. ``OutputEscaping/none`` by default, with which every
    ///     standard filter returns exactly what Shopify's returns.
    public init(
        limits: LiquidLimits = .default, now: Double = 0, utcOffset: Int = 0, outputEscaping: OutputEscaping = .none
    ) {
        self.limits = limits
        self.now = now
        self.utcOffset = utcOffset
        self.outputEscaping = outputEscaping
    }
}
