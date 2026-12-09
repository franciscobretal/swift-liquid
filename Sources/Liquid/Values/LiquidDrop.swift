/// A host object that templates read key by key, without converting it to a ``LiquidValue`` up front.
///
/// Drops are synchronous: a render never waits, so a drop must already hold, or compute without I/O, what it returns.
/// They are reference types and are compared by identity: two ``AnyLiquidDrop`` boxes are equal when they hold the
/// same instance. Every requirement but ``value(for:)`` has a default.
///
/// Wrap a drop in ``AnyLiquidDrop`` to pass it as a ``LiquidValue/drop(_:)``. <doc:WorkingWithValues> has an
/// example.
public protocol LiquidDrop: AnyObject, Sendable {
    /// The value for `key`, or `nil` when the drop has none.
    func value(for key: String) -> LiquidValue?

    /// What the `size` lookup and filter report, or `nil` to have no size.
    var liquidSize: Int? { get }

    /// The elements a `for` loop iterates, or `nil` when the drop is not a collection.
    var liquidElements: [LiquidValue]? { get }

    /// A plain value that stands for the drop when it is output or compared, or `nil` to keep the drop.
    func toLiquid() -> LiquidValue?
}

extension LiquidDrop {
    /// No size by default.
    public var liquidSize: Int? { nil }

    /// Not a collection by default.
    public var liquidElements: [LiquidValue]? { nil }

    /// The drop stands for itself by default.
    public func toLiquid() -> LiquidValue? { nil }
}
