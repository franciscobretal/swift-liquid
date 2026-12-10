import Liquid

/// A drop that holds more elements than any loop may run.
final class TortureHugeDrop: LiquidDrop {
    private let elements = Array(repeating: LiquidValue.int(1), count: 2_000_000)

    func value(for key: String) -> LiquidValue? { nil }
    var liquidElements: [LiquidValue]? { elements }
}
