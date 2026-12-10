import Liquid

/// A drop whose plain value contains the drop itself, so every walk over values meets a cycle.
final class CyclicDrop: LiquidDrop {
    let shape: Int

    init(shape: Int) {
        self.shape = shape
    }

    func value(for key: String) -> LiquidValue? {
        .drop(AnyLiquidDrop(self))
    }

    var liquidElements: [LiquidValue]? {
        shape == 1 ? [.drop(AnyLiquidDrop(self))] : nil
    }

    func toLiquid() -> LiquidValue? {
        let me = LiquidValue.drop(AnyLiquidDrop(self))
        switch shape {
        case 0: return .object(["parent": me, "child": me])
        case 1: return .array([me, me, me])
        default: return me
        }
    }
}
