extension LiquidRange {
    /// Whether a number lies between the range's bounds, as Ruby's `Range#include?` decides it for numbers, comparing
    /// an integer with a double exactly.
    func containsNumber(_ value: LiquidValue) -> Bool {
        guard let fromLower = LiquidValue.int(lowerBound).numericOrder(comparedTo: value),
            let toUpper = value.numericOrder(comparedTo: .int(upperBound))
        else {
            return false
        }
        return fromLower != .descending && toUpper != .descending
    }
}
