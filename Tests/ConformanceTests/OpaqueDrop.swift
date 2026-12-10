import Liquid

/// liquid-spec's `OpaqueDrop`: has no plain value in Ruby and is output through its `to_s`, `opaque`. A
/// ``LiquidDrop`` is output through the value it stands for, so this one stands for the string `opaque`.
///
/// It therefore behaves as that string everywhere, not only in output: here `drop == "opaque"` is true and
/// `drop.size` is 6, where in Ruby the drop equals no string and has no `size`. No liquid-spec case that runs
/// depends on either.
final class OpaqueDrop: LiquidDrop {
    func value(for key: String) -> LiquidValue? { nil }

    func toLiquid() -> LiquidValue? { "opaque" }
}
