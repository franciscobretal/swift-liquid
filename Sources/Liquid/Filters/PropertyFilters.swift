/// The filters that select elements by a property: `where`, `reject`, `has`, `find` and `find_index`.
///
/// With one argument an element matches when its property is truthy; with two, when the property equals the second
/// argument. An element that cannot be indexed at all (`nil`, a float, a boolean) makes the filter return `nil`, and
/// one indexed by a property of the wrong type (an integer by a string) is an error, as in Shopify.
enum PropertyFilters {
    static let all: [Filter] = [whereFilter, reject, has, find, findIndex]

    static let whereFilter = FilterBuilder.make("where", required: 1, optional: 1, readsProperties: true) {
        input, run in
        try selecting(input, run, keepMatches: true)
    }

    static let reject = FilterBuilder.make("reject", required: 1, optional: 1, readsProperties: true) { input, run in
        try selecting(input, run, keepMatches: false)
    }

    static let has = FilterBuilder.make("has", required: 1, optional: 1, readsProperties: true) { input, run in
        guard let index = try firstMatch(input, run) else {
            return .null
        }
        return .bool(index >= 0)
    }

    static let find = FilterBuilder.make("find", required: 1, optional: 1, readsProperties: true) { input, run in
        let elements = try FilterValues.elements(input, run)
        guard let index = try firstMatch(in: elements, run), index >= 0 else {
            return .null
        }
        return elements[index]
    }

    static let findIndex = FilterBuilder.make("find_index", required: 1, optional: 1, readsProperties: true) {
        input, run in
        guard let index = try firstMatch(input, run), index >= 0 else {
            return .null
        }
        return .int(index)
    }

    private static func selecting(_ input: LiquidValue, _ run: FilterRun, keepMatches: Bool) throws -> LiquidValue {
        var kept: [LiquidValue] = []
        for element in try FilterValues.elements(input, run) {
            guard let matched = try matches(element, run) else {
                return .null
            }
            if matched == keepMatches {
                kept.append(element)
            }
        }
        return .array(kept)
    }

    private static func firstMatch(_ input: LiquidValue, _ run: FilterRun) throws -> Int? {
        try firstMatch(in: FilterValues.elements(input, run), run)
    }

    /// The index of the first matching element, -1 when none matches, or `nil` when an element cannot be indexed
    /// before a match is found.
    private static func firstMatch(in elements: [LiquidValue], _ run: FilterRun) throws -> Int? {
        for (index, element) in elements.enumerated() {
            guard let matched = try matches(element, run) else {
                return nil
            }
            if matched {
                return index
            }
        }
        return -1
    }

    /// Whether `element` matches, or `nil` when it cannot be indexed.
    private static func matches(_ element: LiquidValue, _ run: FilterRun) throws -> Bool? {
        guard let value = try PropertyLookup.value(of: element, at: run.argument(0) ?? .null, run) else {
            return nil
        }
        guard let target = run.argument(1), target != .null else {
            return value.isTruthy
        }
        try run.budget.charge(reading: value)
        return try FilterValues.traversing { try value.liquidEquals(target) }
    }
}
