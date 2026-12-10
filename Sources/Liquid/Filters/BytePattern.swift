/// Finds a byte sequence in another in time linear in both, whatever they hold (Knuth–Morris–Pratt), so a filter
/// that searches text a template controls never does quadratic work. ``ByteSearch`` answers only whether one string
/// contains another; filters need where.
struct BytePattern {
    /// The bytes searched for.
    let needle: [UInt8]
    private let fallback: [Int]

    init(_ needle: String) {
        self.init(bytes: Array(needle.utf8))
    }

    init(bytes needle: [UInt8]) {
        self.needle = needle
        self.fallback = Self.fallbackTable(needle)
    }

    /// The first position at or after `start` where the needle starts in `haystack`, or `nil`.
    func firstMatch(in haystack: [UInt8], from start: Int = 0) -> Int? {
        guard !needle.isEmpty else {
            return start <= haystack.count ? start : nil
        }
        var matched = 0
        var position = start
        while position < haystack.count {
            matched = advance(matched, with: haystack[position])
            position += 1
            if matched == needle.count {
                return position - matched
            }
        }
        return nil
    }

    /// The last position where the needle starts in `haystack`, or `nil`.
    func lastMatch(in haystack: [UInt8]) -> Int? {
        let reversed = BytePattern(bytes: needle.reversed())
        guard let match = reversed.firstMatch(in: haystack.reversed()) else {
            return nil
        }
        return haystack.count - match - needle.count
    }

    private func advance(_ matched: Int, with byte: UInt8) -> Int {
        var matched = matched
        while matched > 0 && needle[matched] != byte {
            matched = fallback[matched - 1]
        }
        return needle[matched] == byte ? matched + 1 : 0
    }

    private static func fallbackTable(_ needle: [UInt8]) -> [Int] {
        var table = [Int](repeating: 0, count: needle.count)
        var matched = 0
        for position in needle.indices.dropFirst() {
            while matched > 0 && needle[position] != needle[matched] {
                matched = table[matched - 1]
            }
            if needle[position] == needle[matched] {
                matched += 1
            }
            table[position] = matched
        }
        return table
    }
}
