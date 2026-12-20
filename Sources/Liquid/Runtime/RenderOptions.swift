/// Settings for one render that override the environment's, or that only make sense per render: the limits, a
/// deadline, the moment and UTC offset that date filters use, and the registers custom tags and filters read.
///
/// ```swift
/// let options = RenderOptions(
///     limits: LiquidLimits(maxOutputBytes: 64 * 1024),
///     deadline: .now + .milliseconds(250),
///     now: 1_767_225_600,
///     utcOffset: 3_600
/// )
/// let html = try template.render(["page": page], options: options)
/// ```
public struct RenderOptions: Sendable {
    /// The largest ``utcOffset`` accepted, in either direction: 18 hours, in seconds.
    public static let maxUTCOffset = 18 * 3_600

    /// The limits of this render, or `nil` for the environment's.
    public var limits: LiquidLimits?
    /// The moment this render must finish by, or `nil` for none. When the limits also set
    /// ``LiquidLimits/maxRenderDuration``, the earlier of the two applies.
    public var deadline: ContinuousClock.Instant?
    /// The moment filters treat as now, in seconds since 1970-01-01T00:00:00Z, or `nil` for the system's wall-clock
    /// time, read once when the render starts. Pass a fixed moment to make a render that uses dates reproducible.
    public var now: Double?
    /// The offset from UTC that filters show dates in, in seconds east of UTC, at most ``maxUTCOffset`` either way.
    /// UTC by default.
    public var utcOffset: Int
    /// Values the host passes to its custom tags and filters for this render, such as the request's locale or a
    /// service that builds URLs. None by default.
    ///
    /// Tags read and set them with ``RenderContext/subscript(register:)``; filters read them, as passed here, in
    /// ``FilterContext/registers``. Templates cannot read them.
    public var registers: [String: any Sendable]
    /// What watches this render enter and leave its partials, or `nil` for nothing. None by default.
    ///
    /// See ``RenderObserver``.
    public var observer: (any RenderObserver)?

    /// Creates options; each one left out keeps the environment's setting or the default described on its property.
    ///
    /// - Parameters:
    ///   - limits: The limits of this render, or `nil` for the environment's.
    ///   - deadline: The moment the render must finish by, or `nil` for none.
    ///   - now: The moment filters treat as now, in seconds since the Unix epoch, or `nil` for the wall clock.
    ///   - utcOffset: The offset from UTC dates are shown in, in seconds east of UTC.
    ///   - registers: Values for the host's custom tags and filters.
    ///   - observer: What watches the render enter and leave its partials, or `nil` for nothing.
    public init(
        limits: LiquidLimits? = nil, deadline: ContinuousClock.Instant? = nil, now: Double? = nil, utcOffset: Int = 0,
        registers: [String: any Sendable] = [:], observer: (any RenderObserver)? = nil
    ) {
        self.limits = limits
        self.deadline = deadline
        self.now = now
        self.utcOffset = utcOffset
        self.registers = registers
        self.observer = observer
    }
}
