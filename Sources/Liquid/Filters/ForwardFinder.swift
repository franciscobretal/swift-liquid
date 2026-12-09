/// Finds successive occurrences of a needle for start positions that only move forward, remembering the last match
/// so no byte is searched twice.
struct ForwardFinder {
    private let search: BytePattern
    private var match: Int?
    private var searchedUpTo = 0
    private var exhausted = false

    init(_ search: BytePattern) {
        self.search = search
    }

    /// The first match at or after `start`, or `nil`. Each `start` must be at least the previous one.
    mutating func next(in haystack: [UInt8], from start: Int) -> Int? {
        if let match, match >= start {
            return match
        }
        guard !exhausted else {
            return nil
        }
        match = search.firstMatch(in: haystack, from: max(start, searchedUpTo))
        searchedUpTo = match.map { $0 + 1 } ?? haystack.count
        exhausted = match == nil
        return match
    }
}
