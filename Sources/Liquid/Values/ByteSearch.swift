/// Substring search over UTF-8 bytes in linear time, so that a template cannot make `contains` take time
/// proportional to the product of two long strings.
enum ByteSearch {
    /// Whether `needle`'s bytes appear in `haystack`'s, as Ruby's `String#include?` decides it.
    static func contains(_ haystack: String, _ needle: String) -> Bool {
        let pattern = Array(needle.utf8)
        guard !pattern.isEmpty else {
            return true
        }
        let failure = failureTable(pattern)
        var matched = 0
        for byte in haystack.utf8 {
            while matched > 0 && pattern[matched] != byte {
                matched = failure[matched - 1]
            }
            if pattern[matched] == byte {
                matched += 1
            }
            if matched == pattern.count {
                return true
            }
        }
        return false
    }

    /// For each prefix of `pattern`, the length of its longest proper prefix that is also its suffix
    /// (Knuth–Morris–Pratt).
    private static func failureTable(_ pattern: [UInt8]) -> [Int] {
        var table = [Int](repeating: 0, count: pattern.count)
        var length = 0
        for position in pattern.indices.dropFirst() {
            while length > 0 && pattern[position] != pattern[length] {
                length = table[length - 1]
            }
            if pattern[position] == pattern[length] {
                length += 1
            }
            table[position] = length
        }
        return table
    }
}
