/// An inclusive range of integers, as written `(first..last)` in a template.
///
/// Unlike `ClosedRange`, a range whose upper bound is below its lower bound is valid and empty, because Liquid allows
/// `(5..1)`: it iterates nothing and still prints as `5..1`.
public struct LiquidRange: Sendable, Hashable {
    /// The first integer of the range.
    public let lowerBound: Int
    /// The last integer of the range.
    public let upperBound: Int

    /// Creates a range from `lowerBound` through `upperBound`.
    ///
    /// - Parameters:
    ///   - lowerBound: The first integer.
    ///   - upperBound: The last integer. Below `lowerBound`, the range is empty.
    public init(_ lowerBound: Int, _ upperBound: Int) {
        self.lowerBound = lowerBound
        self.upperBound = upperBound
    }

    /// Whether the range holds no integer.
    public var isEmpty: Bool {
        upperBound < lowerBound
    }

    /// The number of integers in the range, or `nil` when it does not fit an `Int`.
    public var count: Int? {
        guard !isEmpty else {
            return 0
        }
        let (span, overflow) = upperBound.subtractingReportingOverflow(lowerBound)
        guard !overflow else {
            return nil
        }
        let (count, tooLarge) = span.addingReportingOverflow(1)
        return tooLarge ? nil : count
    }
}
