/// A walk over a value that had to stop: the value nests deeper than ``LiquidValue/maxTraversalDepth``, as a drop
/// that contains itself does, or holds more elements than the walk may visit.
package struct ValueTraversalFailure: Error, Sendable, Equatable {
    /// Why the walk stopped.
    package let message: String

    /// The value nests deeper than ``LiquidValue/maxTraversalDepth``.
    package static let tooDeep = ValueTraversalFailure(
        message: "The value nests more than \(LiquidValue.maxTraversalDepth) levels")
    /// The value holds more elements than the walk may visit.
    package static let tooLarge = ValueTraversalFailure(
        message: "The value holds more than \(LiquidValue.defaultTraversalBudget) elements")
}
