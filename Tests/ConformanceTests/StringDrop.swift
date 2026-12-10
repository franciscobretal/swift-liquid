import Liquid

/// liquid-spec's `StringDrop`: stands for its string, or for `nil` when it has none.
final class StringDrop: LiquidDrop {
    let value: String?

    init(value: String?) {
        self.value = value
    }

    func value(for key: String) -> LiquidValue? { nil }

    func toLiquid() -> LiquidValue? { value.map(LiquidValue.string) ?? .null }
}
