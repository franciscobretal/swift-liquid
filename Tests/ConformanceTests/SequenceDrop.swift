import Liquid

/// liquid-spec's `SequenceDrop`: a collection of `first`, `second` and `third`.
///
/// It offers what Liquid reads from a collection: iteration, `size`, `first` and `last`, and the filters that take
/// an array. The Ruby object also includes `Enumerable`, whose other methods, such as `min` or `include?`, a
/// template cannot call on a drop anyway; they have no counterpart here.
final class SequenceDrop: LiquidDrop {
    func value(for key: String) -> LiquidValue? { nil }

    var liquidSize: Int? { 3 }

    var liquidElements: [LiquidValue]? { ["first", "second", "third"] }
}
