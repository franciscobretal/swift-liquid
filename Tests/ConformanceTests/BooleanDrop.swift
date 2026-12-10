import Liquid

/// liquid-spec's `BooleanDrop`: stands for its boolean, so it is output as `true` or `false` and is falsy when false.
final class BooleanDrop: LiquidDrop {
    let value: Bool

    init(value: Bool) {
        self.value = value
    }

    func value(for key: String) -> LiquidValue? { nil }

    func toLiquid() -> LiquidValue? { .bool(value) }
}
