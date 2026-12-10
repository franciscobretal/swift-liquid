import Liquid

/// A drop whose every property is itself.
final class TortureSelfDrop: LiquidDrop {
    func value(for key: String) -> LiquidValue? { .drop(AnyLiquidDrop(self)) }
    func toLiquid() -> LiquidValue? { [.drop(AnyLiquidDrop(self))] }
}
