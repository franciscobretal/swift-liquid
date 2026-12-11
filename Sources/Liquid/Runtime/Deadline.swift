/// The moment a render must end by, kept as its distance from a moment fixed the first time the process renders.
///
/// The render state is read on every node, and a filter's context is copied on every call. A struct that stores a
/// `ContinuousClock.Instant` has no fixed layout, because the standard library may change that type's: its fields
/// are then found, and its copies made, through type metadata at run time. A `Duration` has a fixed layout.
struct Deadline: Sendable {
    private static let origin = ContinuousClock.now

    /// How long after ``origin`` the deadline is; zero for a deadline at or before it, which has passed.
    private let offset: Duration

    init(_ instant: ContinuousClock.Instant) {
        offset = instant > Self.origin ? Self.origin.duration(to: instant) : .zero
    }

    /// Whether the clock has reached the deadline. Not inlined: a function that reads the clock makes room for an
    /// instant, whose size it asks the runtime for on entry, and the callers are entered on every node.
    @inline(never)
    func hasPassed() -> Bool {
        Self.origin.duration(to: .now) >= offset
    }
}
