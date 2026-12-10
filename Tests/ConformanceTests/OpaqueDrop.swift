import Liquid

/// liquid-spec's `OpaqueDrop`: has no plain value in Ruby and is output through its `to_s`, `opaque`. A
/// ``LiquidDrop`` is output through the value it stands for, so this one stands for the string `opaque`.
final class OpaqueDrop: LiquidDrop {
    func value(for key: String) -> LiquidValue? { nil }

    func toLiquid() -> LiquidValue? { "opaque" }
}
