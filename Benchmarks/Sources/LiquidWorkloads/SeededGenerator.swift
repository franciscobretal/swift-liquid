/// A SplitMix64 generator, so that every run builds the same data and allocation counts stay comparable.
public struct SeededGenerator: RandomNumberGenerator, Sendable {
    private var state: UInt64

    /// Creates a generator that produces the same sequence for the same `seed`.
    ///
    /// - Parameter seed: The starting state.
    public init(seed: UInt64) {
        state = seed
    }

    /// The next value of the sequence.
    ///
    /// - Returns: 64 pseudo-random bits.
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }

    /// One of `choices`, picked by the next value.
    ///
    /// - Parameter choices: A non-empty list.
    /// - Returns: The chosen element.
    public mutating func pick<Element>(_ choices: [Element]) -> Element {
        choices[Int(next() % UInt64(choices.count))]
    }

    /// An integer in `range`.
    ///
    /// - Parameter range: The bounds, inclusive.
    /// - Returns: The integer.
    public mutating func int(in range: ClosedRange<Int>) -> Int {
        range.lowerBound + Int(next() % UInt64(range.count))
    }
}
