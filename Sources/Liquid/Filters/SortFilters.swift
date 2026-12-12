/// `sort` and `sort_natural`. Both are stable and compare in `O(n log n)` comparisons, each bounded by the size of
/// the values compared; `nil` sorts last.
enum SortFilters {
    static let all: [Filter] = [sort, sortNatural]

    static let sort = FilterBuilder.make("sort", optional: 1, readsProperties: true) { input, run in
        try sorted(input, run) { left, right in
            try orderPlacingNilLast(left, right) { first, second in
                guard let order = try FilterValues.compare(first, second) else {
                    throw FilterError.argument("cannot sort values of incompatible types")
                }
                return order
            }
        }
    }

    static let sortNatural = FilterBuilder.make("sort_natural", optional: 1, readsProperties: true) { input, run in
        let text: (LiquidValue) throws -> LiquidValue = { $0 == .null ? .null : .string(try run.text($0)) }
        return try sorted(input, run, keyedBy: text) { left, right in
            try orderPlacingNilLast(left, right) { first, second in
                FilterValues.compareIgnoringCase(first.stringValue ?? "", second.stringValue ?? "")
            }
        }
    }

    /// The elements of `input` sorted by `order` on themselves, or on the property named by the first argument;
    /// `nil` when a property is asked of an element that cannot be indexed.
    private static func sorted(
        _ input: LiquidValue, _ run: FilterRun, keyedBy key: (LiquidValue) throws -> LiquidValue = { $0 },
        by order: (LiquidValue, LiquidValue) throws -> LiquidValue.Order
    ) throws -> LiquidValue {
        let elements = try FilterValues.elements(input, run)
        guard let found = try sortKeys(elements, property: run.argument(0) ?? .null, run) else {
            return .null
        }
        for found in found {
            try run.budget.charge(reading: found)
        }
        let keys = try found.map(key)
        var indices = Array(elements.indices)
        try indices.sort { left, right in
            let comparison = try order(keys[left], keys[right])
            return comparison == .ascending || (comparison == .same && left < right)
        }
        return .array(indices.map { elements[$0] })
    }

    private static func sortKeys(
        _ elements: [LiquidValue], property: LiquidValue, _ run: FilterRun
    ) throws -> [LiquidValue]? {
        guard property != .null else {
            return elements
        }
        guard elements.allSatisfy(PropertyLookup.isIndexable) else {
            return nil
        }
        var keys: [LiquidValue] = []
        keys.reserveCapacity(elements.count)
        for element in elements {
            guard let key = try PropertyLookup.value(of: element, at: property, run) else {
                return nil
            }
            keys.append(key)
        }
        return keys
    }

    private static func orderPlacingNilLast(
        _ left: LiquidValue, _ right: LiquidValue,
        _ compare: (LiquidValue, LiquidValue) throws -> LiquidValue.Order
    ) throws -> LiquidValue.Order {
        switch (left, right) {
        case (.null, .null): return .same
        case (.null, _): return .descending
        case (_, .null): return .ascending
        default: return try compare(left, right)
        }
    }
}
