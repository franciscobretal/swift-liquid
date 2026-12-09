extension LiquidRange {
    /// Whether a number lies between the range's bounds, as Ruby's `Range#include?` decides it for numbers.
    func containsNumber(_ value: LiquidValue) -> Bool {
        guard let number = value.number else {
            return false
        }
        return Double(lowerBound) <= number && number <= Double(upperBound)
    }
}
