/// A type-erased ``LiquidDrop``, so that ``LiquidValue`` stays `Hashable` and `Sendable`.
///
/// Equality and hashing use the identity of the boxed instance: a drop is one host object, and two distinct objects
/// are different values even when they expose the same keys.
public struct AnyLiquidDrop: Sendable, Hashable {
    /// The boxed drop.
    public let base: any LiquidDrop

    /// Boxes `base`.
    public init(_ base: any LiquidDrop) {
        self.base = base
    }

    /// Whether both boxes hold the same instance.
    public static func == (lhs: AnyLiquidDrop, rhs: AnyLiquidDrop) -> Bool {
        lhs.base === rhs.base
    }

    /// Hashes the identity of the boxed instance.
    public func hash(into hasher: inout Hasher) {
        hasher.combine(ObjectIdentifier(base))
    }
}
