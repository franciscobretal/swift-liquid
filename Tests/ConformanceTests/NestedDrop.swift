import Liquid

/// liquid-spec's `NestedDrop`: stands for its integer; `value` is that integer, `nested` the drop itself, and
/// `square` a new drop holding the integer squared.
final class NestedDrop: LiquidDrop {
    let value: Int

    init(value: Int) {
        self.value = value
    }

    func value(for key: String) -> LiquidValue? {
        switch key {
        case "value": .int(value)
        case "nested": .drop(AnyLiquidDrop(self))
        case "square": square
        default: nil
        }
    }

    private var square: LiquidValue? {
        let (squared, overflow) = value.multipliedReportingOverflow(by: value)
        return overflow ? nil : .drop(AnyLiquidDrop(NestedDrop(value: squared)))
    }

    func toLiquid() -> LiquidValue? { .int(value) }
}
