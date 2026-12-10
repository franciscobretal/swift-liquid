import Liquid

/// liquid-spec's `SequenceDrop`: a collection of `first`, `second` and `third`.
final class SequenceDrop: LiquidDrop {
    func value(for key: String) -> LiquidValue? { nil }

    var liquidSize: Int? { 3 }

    var liquidElements: [LiquidValue]? { ["first", "second", "third"] }
}
