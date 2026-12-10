import Liquid

/// liquid-spec's `NilDrop`: stands for `nil`, so it outputs nothing and is falsy.
final class NilDrop: LiquidDrop {
    func value(for key: String) -> LiquidValue? { nil }

    func toLiquid() -> LiquidValue? { .null }
}
