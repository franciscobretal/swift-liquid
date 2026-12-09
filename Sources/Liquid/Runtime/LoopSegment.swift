/// The elements a loop visits, worked out without copying a range or an array.
///
/// A range stays two integers however many it spans, so `(1..1000000000)` costs nothing until it is iterated, and
/// iterating it stops at ``LiquidLimits/maxLoopIterations``.
struct LoopSegment {
    private enum Elements {
        case values(ArraySlice<LiquidValue>)
        case integers(first: Int)
    }

    private let elements: Elements
    private let reversed: Bool
    /// The number of elements.
    let count: Int

    /// The elements of `collection` with positions in `from..<to`, as Shopify's `slice_collection` takes them: an
    /// array's elements, an object's key-value pairs, a range's integers, a drop's elements, or a non-empty string
    /// as a single element whatever the bounds, as in Shopify. Any other value has none.
    init(_ collection: LiquidValue, from: Int, to: Int?, reversed: Bool = false) {
        self.reversed = reversed
        let resolved = collection.resolvedForOutput
        switch resolved {
        case .range(let range):
            let (first, count) = Self.slice(range, from: from, to: to)
            elements = .integers(first: first)
            self.count = count
        case .string, .safe:
            let values = resolved.isLiquidEmpty ? [] : [resolved]
            elements = .values(values[...])
            count = values.count
        case let other:
            let values = Self.slice(Self.values(of: other), from: from, to: to)
            elements = .values(values)
            count = values.count
        }
    }

    /// The element at `position`, counted from 0 in the order the loop visits them.
    func element(at position: Int) -> LiquidValue {
        let index = reversed ? count - 1 - position : position
        switch elements {
        case .values(let values): return values[values.startIndex + index]
        // The slice lies inside the range, so neither sum passes its upper bound.
        case .integers(let first): return .int(first + index)
        }
    }

    private static func values(of collection: LiquidValue) -> [LiquidValue] {
        switch collection {
        case .array(let elements): elements
        case .object(let object): object.map { .array([.string($0.key), $0.value]) }
        case .drop(let drop): drop.base.liquidElements ?? []
        default: []
        }
    }

    private static func bounds(count: Int, from: Int, to: Int?) -> Range<Int> {
        let start = min(max(from, 0), count)
        let end = min(max(to ?? count, start), count)
        return start..<end
    }

    private static func slice(_ values: [LiquidValue], from: Int, to: Int?) -> ArraySlice<LiquidValue> {
        values[bounds(count: values.count, from: from, to: to)]
    }

    /// The first integer and the count of a range's slice. A range too wide for its count to fit an `Int` is
    /// treated as `Int.max` long, which no loop reaches.
    private static func slice(_ range: LiquidRange, from: Int, to: Int?) -> (first: Int, count: Int) {
        let bounds = bounds(count: range.count ?? Int.max, from: from, to: to)
        return (range.lowerBound + bounds.lowerBound, bounds.count)
    }
}
