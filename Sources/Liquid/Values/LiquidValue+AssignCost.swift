extension LiquidValue {
    /// What a value counts against ``LiquidLimits/maxAssignBytes``: the UTF-8 bytes of a string, and for an array
    /// or object the memory of its elements, each counted as one value. Other values count nothing.
    ///
    /// It is computed in constant time, so checking every `assign` costs nothing in proportion to the value.
    package var assignCost: Int {
        switch self {
        case .string(let text), .safe(let text): text.utf8.count
        case .array(let elements): Self.assignCost(ofElements: elements.count)
        case .object(let object): Self.assignCost(ofElements: object.count)
        default: 0
        }
    }

    /// What an array or object of `count` elements counts against ``LiquidLimits/maxAssignBytes``: the memory of
    /// its elements, each counted as one value, or `Int.max` when that does not fit an `Int`.
    package static func assignCost(ofElements count: Int) -> Int {
        let (bytes, overflow) = count.multipliedReportingOverflow(by: MemoryLayout<LiquidValue>.stride)
        return overflow ? Int.max : bytes
    }
}
