/// Watches a ``TagParser``'s `isAtEnd` for a host's loop that reads nothing: one that asks whether the markup is
/// read, is told it is not, and reads nothing, again and again.
final class StallWatch {
    /// How many times in a row `isAtEnd` may answer `false` at one position before it answers `true`.
    static let maxStalls = 1_000

    private var position = -1
    private var stalls = 0

    /// Records that `isAtEnd` is asked at `position`, and returns whether the loop asking has stalled there.
    func hasStalled(at position: Int) -> Bool {
        guard position == self.position else {
            self.position = position
            stalls = 0
            return false
        }
        stalls += 1
        return stalls >= Self.maxStalls
    }
}
