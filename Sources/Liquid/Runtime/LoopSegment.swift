/// The elements a loop visits, worked out without copying a range, an array or an object.
///
/// A range stays two integers however many it spans, so `(1..1000000000)` costs nothing until it is iterated, and
/// iterating it stops at ``LiquidLimits/maxLoopIterations``. An object's pairs are read one at a time.
struct LoopSegment {
    private enum Elements {
        case values(ArraySlice<LiquidValue>)
        case pairs(LiquidObject, first: Int)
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
            (elements, count) = Self.slice(range, from: from, to: to)
        case .object(let object):
            let bounds = Self.bounds(count: object.count, from: from, to: to)
            (elements, count) = (.pairs(object, first: bounds.lowerBound), bounds.count)
        case .string, .safe:
            let values = resolved.isLiquidEmpty ? [] : [resolved]
            (elements, count) = (.values(values[...]), values.count)
        case let other:
            let values = Self.values(of: other)
            let slice = values[Self.bounds(count: values.count, from: from, to: to)]
            (elements, count) = (.values(slice), slice.count)
        }
    }

    /// The element at `position`, counted from 0 in the order the loop visits them.
    func element(at position: Int) -> LiquidValue {
        let index = reversed ? count - 1 - position : position
        switch elements {
        case .values(let values):
            return values[values.startIndex + index]
        case .pairs(let object, let first):
            return object.pair(at: first + index).map { .array([.string($0.key), $0.value]) } ?? .null
        case .integers(let first):
            let (value, overflow) = first.addingReportingOverflow(index)
            return overflow ? .null : .int(value)
        }
    }

    /// `from + limit`, the end of a slice, saturated at the bounds of `Int`. Ruby's integers do not overflow, and
    /// a saturated end selects the same elements, since no collection reaches either bound.
    static func end(from: Int, limit: Int) -> Int {
        let (end, overflow) = from.addingReportingOverflow(limit)
        guard overflow else {
            return end
        }
        return limit > 0 ? Int.max : Int.min
    }

    private static func values(of collection: LiquidValue) -> [LiquidValue] {
        switch collection {
        case .array(let elements): elements
        case .drop(let drop): drop.base.liquidElements ?? []
        default: []
        }
    }

    private static func bounds(count: Int, from: Int, to: Int?) -> Range<Int> {
        let start = min(max(from, 0), count)
        let end = min(max(to ?? count, start), count)
        return start..<end
    }

    /// The integers of a range's slice. A range too wide for its count to fit an `Int` is treated as `Int.max`
    /// long, which no loop reaches. An empty slice starts nowhere, so its first integer is never computed.
    private static func slice(_ range: LiquidRange, from: Int, to: Int?) -> (Elements, Int) {
        let bounds = bounds(count: range.count ?? Int.max, from: from, to: to)
        let (first, overflow) = range.lowerBound.addingReportingOverflow(bounds.lowerBound)
        guard !bounds.isEmpty, !overflow else {
            return (.values([]), 0)
        }
        return (.integers(first: first), bounds.count)
    }
}
