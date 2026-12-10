import Liquid

/// liquid-spec's `NumberDrop`: stands for its integer, which filters such as `plus` see.
final class NumberDrop: LiquidDrop {
    let value: Int

    init(value: Int) {
        self.value = value
    }

    func value(for key: String) -> LiquidValue? { nil }

    func toLiquid() -> LiquidValue? { .int(value) }
}
