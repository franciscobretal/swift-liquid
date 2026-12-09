extension FilterValues {
    /// Ruby's `<=>`, as `sort` orders values: numbers exactly by value, strings byte by byte, arrays element by
    /// element and then by length, and any other two values only when they are equal. `nil` when the two cannot be
    /// ordered, as a string and a number cannot.
    ///
    /// Conditions order values with ``LiquidValue/liquidOrder(comparedTo:)`` instead, which never orders arrays.
    static func compare(_ left: LiquidValue, _ right: LiquidValue, depth: Int = 0) throws -> LiquidValue.Order? {
        switch (left.resolvedForOutput, right.resolvedForOutput) {
        case (let first, let second) where first.isNumber && second.isNumber:
            return first.numericOrder(comparedTo: second)
        case (let first, let second) where first.stringValue != nil && second.stringValue != nil:
            return LiquidValue.Order(bytesOf: (first.stringValue ?? "").utf8, (second.stringValue ?? "").utf8)
        case (.array(let first), .array(let second)):
            return try compareArrays(first, second, depth: depth)
        case (let first, let second):
            return try traversing { try first.liquidEquals(second) } ? .same : nil
        }
    }

    /// Ruby's `casecmp` of two texts: ASCII letters compared without case, then byte by byte.
    static func compareIgnoringCase(_ left: String, _ right: String) -> LiquidValue.Order {
        LiquidValue.Order(
            bytesOf: left.utf8.lazy.map(ASCII.lowercased),
            right.utf8.lazy.map(ASCII.lowercased))
    }

    private static func compareArrays(
        _ first: [LiquidValue], _ second: [LiquidValue], depth: Int
    ) throws -> LiquidValue.Order? {
        guard depth < LiquidValue.maxTraversalDepth else {
            return nil
        }
        for (left, right) in zip(first, second) {
            guard let order = try compare(left, right, depth: depth + 1) else {
                return nil
            }
            if order != .same {
                return order
            }
        }
        return LiquidValue.Order(first.count, second.count)
    }
}
