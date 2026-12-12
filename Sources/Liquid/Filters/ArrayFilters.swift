/// The filters that read and rebuild collections. Collections are iterated as Shopify iterates them (see
/// ``FilterValues/elements(_:_:)``), and every array they build is checked against the limit.
enum ArrayFilters {
    static let all: [Filter] = [size, join, first, last, concat, reverse, compact, uniq, map, sum]

    /// How many elements `join` writes between readings of the clock: writing them is scored when the call returns.
    private static let elementsPerDeadlineCheck = 4_096

    /// Counting the characters of a string reads all of it, so the string's bytes are charged as text read.
    static let size = FilterBuilder.make("size") { input, run in
        let value = input.resolvedForOutput
        run.budget.record(value.stringValue?.utf8.count ?? 0)
        return .int(count(of: value))
    }

    /// `join` treats the HTML safety of its elements and separator as ``HTMLAssembly`` describes. The default
    /// separator, a space, is plain text like any other, so joining plain elements gives the same text whatever the
    /// escaping.
    static let join = FilterBuilder.make("join", optional: 1) { input, run in
        let separator = run.argument(0) ?? .string(" ")
        let elements = try FilterValues.elements(input, run)
        let assembly = HTMLAssembly(elements.count > 1 ? elements + [separator] : elements, run)
        var builder = run.textBuilder()
        for (index, element) in elements.enumerated() {
            if index > 0 {
                try assembly.append(separator, to: &builder)
            }
            if index % Self.elementsPerDeadlineCheck == 0 {
                try run.budget.checkDeadline()
            }
            try assembly.append(element, to: &builder)
        }
        return assembly.result(builder)
    }

    /// `first` reads a value as a path's `.first` does, except that an object gives its first `[key, value]` pair
    /// even when it holds a `first` key, as Ruby's `Hash#first` does.
    static let first = FilterBuilder.make("first") { input, run in
        guard case .object(let object) = input.resolvedForOutput else {
            return input.lookup(.string("first")) ?? .null
        }
        guard let key = object.keys.first else {
            return .null
        }
        try run.check(bytes: LiquidValue.assignCost(ofElements: 2) + key.utf8.count)
        return .array([.string(key), object[key] ?? .null])
    }

    /// `last` reads a value as a path's `.last` does; an object has no last element.
    static let last = FilterBuilder.make("last") { input, _ in
        guard case .object = input.resolvedForOutput else {
            return input.lookup(.string("last")) ?? .null
        }
        return .null
    }

    static let concat = FilterBuilder.make("concat", required: 1) { input, run in
        guard case .array(let added) = run.argument(0) else {
            throw FilterError.argument("concat filter requires an array argument")
        }
        let elements = try FilterValues.elements(input, run)
        try run.check(elements: elements.count + added.count)
        return .array(elements + added)
    }

    static let reverse = FilterBuilder.make("reverse") { input, run in
        .array(try FilterValues.elements(input, run).reversed())
    }

    static let compact = FilterBuilder.make("compact", optional: 1, readsProperties: true) { input, run in
        let elements = try FilterValues.elements(input, run)
        guard let property = run.argument(0) else {
            return .array(elements.filter { $0 != .null })
        }
        var kept: [LiquidValue] = []
        for element in elements {
            guard let value = try PropertyLookup.value(of: element, at: property, run) else {
                return .null
            }
            if value != .null {
                kept.append(element)
            }
        }
        return .array(kept)
    }

    static let uniq = FilterBuilder.make("uniq", optional: 1, readsProperties: true) { input, run in
        let elements = try FilterValues.elements(input, run)
        var seen = Set<UniquenessKey>()
        var kept: [LiquidValue] = []
        for element in elements {
            guard let key = try UniquenessKey(of: element.resolvedForOutput, run) else {
                return .null
            }
            if seen.insert(key).inserted {
                kept.append(element)
            }
        }
        return .array(kept)
    }

    static let map = FilterBuilder.make("map", required: 1, readsProperties: true) { input, run in
        let property = run.argument(0) ?? .null
        let elements = try FilterValues.elements(input, run)
        if case .string(let name) = property, name.hasSameBytes(as: "to_liquid") {
            return .array(elements)
        }
        return .array(try elements.map { try PropertyLookup.value(of: $0, at: property, run) ?? .null })
    }

    static let sum = FilterBuilder.make("sum", optional: 1, readsProperties: true) { input, run in
        let elements = try FilterValues.elements(input, run)
        let property = run.argument(0) ?? .null
        let values =
            property == .null
            ? elements : try elements.map { try PropertyLookup.value(of: $0, at: property, run) ?? .int(0) }
        var total = FilterNumber.integer(0)
        for value in try FilterValues.elements(.array(values), run) {
            try run.budget.charge(reading: value)
            total = try total.adding(FilterNumber(value, run.budget))
        }
        return total.value
    }

    /// What `size` reports: characters of text, elements of a collection, Ruby's eight bytes for an integer, and 0
    /// for anything without a size.
    private static func count(of value: LiquidValue) -> Int {
        switch value {
        case .string(let text), .safe(let text): LiquidValue.scalarCount(text)
        case .array(let elements): elements.count
        case .object(let object): object.count
        case .range(let range): range.count ?? Int.max
        case .drop(let drop): drop.base.liquidSize ?? 0
        case .int: MemoryLayout<Int>.size
        case .null, .bool, .double: 0
        }
    }
}
