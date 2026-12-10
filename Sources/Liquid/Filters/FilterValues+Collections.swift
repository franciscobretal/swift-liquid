extension FilterValues {
    /// The elements a filter iterates, as Shopify's `InputIterator` gives them: arrays flattened, an object as one
    /// element, a range or a collection drop element by element, `nil` as none, anything else as one element.
    ///
    /// The array is counted against the limit of `run` as it is built, so a range is never materialised past it, and
    /// each element scores a point, as the filter goes on to visit it.
    static func elements(_ value: LiquidValue, _ run: FilterRun) throws -> [LiquidValue] {
        let elements = try listed(value, run)
        try run.budget.step(reading: elements.count * LiquidValue.textBytesPerPoint)
        return elements
    }

    private static func listed(_ value: LiquidValue, _ run: FilterRun) throws -> [LiquidValue] {
        switch value {
        case .null: return []
        case .array(let elements): return try flattened(elements, run)
        case .range(let range): return try materialized(range, run)
        case .drop(let drop): return try dropElements(drop, run)
        default:
            try run.check(elements: 1)
            return [value]
        }
    }

    /// `elements`, with nested arrays replaced by their elements at every depth.
    ///
    /// Each nested array entered is charged to the call's budget as one value read: an array can hold many
    /// references to one array of empty arrays, which add nothing to the result but would each be walked.
    static func flattened(_ elements: [LiquidValue], _ run: FilterRun) throws -> [LiquidValue] {
        var result: [LiquidValue] = []
        var pending: [(elements: [LiquidValue], next: Int)] = [(elements, 0)]
        while let (current, next) = pending.popLast() {
            guard next < current.count else {
                continue
            }
            pending.append((current, next + 1))
            guard case .array(let nested) = current[next] else {
                try run.check(elements: result.count + 1)
                result.append(current[next])
                continue
            }
            try run.budget.charge(MemoryLayout<LiquidValue>.stride)
            pending.append((nested, 0))
        }
        return result
    }

    /// The integers of `range`, after checking that the array fits the limit.
    static func materialized(_ range: LiquidRange, _ run: FilterRun) throws -> [LiquidValue] {
        guard let count = range.count else {
            throw FilterError.assignBytes(run.name, limit: run.limit)
        }
        try run.check(elements: count)
        guard count > 0 else {
            return []
        }
        return (range.lowerBound...range.upperBound).map(LiquidValue.int)
    }

    private static func dropElements(_ drop: AnyLiquidDrop, _ run: FilterRun) throws -> [LiquidValue] {
        try run.readDrop()
        if let elements = drop.base.liquidElements {
            try run.check(elements: elements.count)
            return elements
        }
        let value = drop.base.toLiquid() ?? .drop(drop)
        if case .drop = value {
            try run.check(elements: 1)
            return [value]
        }
        return try listed(value, run)
    }
}
