import Liquid

/// A drop that answers every key with hostile data, and may claim any size or hold any elements.
final class HostileDrop: LiquidDrop {
    let seed: UInt64
    let depth: Int

    init(seed: UInt64, depth: Int) {
        self.seed = seed
        self.depth = depth
    }

    func value(for key: String) -> LiquidValue? {
        key == "self" ? .drop(AnyLiquidDrop(self)) : HostileData.value(for: key, seed: seed, depth: depth)
    }

    var liquidSize: Int? {
        [nil, 0, 3, Int.max, Int.min][Int(seed % 5)]
    }

    var liquidElements: [LiquidValue]? {
        switch seed % 4 {
        case 0: nil
        case 1: [.drop(AnyLiquidDrop(self)), 1, "two"]
        default: HostileData.pool
        }
    }

    func toLiquid() -> LiquidValue? {
        seed % 3 == 0 ? HostileData.value(for: "toLiquid", seed: seed, depth: depth) : nil
    }
}
