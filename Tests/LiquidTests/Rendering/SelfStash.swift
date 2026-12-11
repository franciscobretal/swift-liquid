import Liquid

/// A value a host filter kept from one render, to hand to another. Only the test that made it reads and writes it,
/// one render after the other.
final class SelfStash: @unchecked Sendable {
    /// The value kept last.
    var value: LiquidValue?
}
