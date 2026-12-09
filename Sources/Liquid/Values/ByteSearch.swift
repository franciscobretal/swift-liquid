/// Substring search over UTF-8 bytes in linear time, so that a template cannot make `contains` take time
/// proportional to the product of two long strings.
///
/// It copies the needle's bytes and builds a table of one `Int32` per byte, five bytes per byte of the needle, freed
/// when the search returns. A needle longer than the haystack is rejected before anything is allocated, and one as
/// long is compared in place, so that memory is at most five times the shorter of two strings already in memory; a
/// render charges both strings to its render score before the search runs.
enum ByteSearch {
    /// Whether `needle`'s bytes appear in `haystack`'s, as Ruby's `String#include?` decides it.
    static func contains(_ haystack: String, _ needle: String) -> Bool {
        let length = needle.utf8.count
        guard length < haystack.utf8.count else {
            return length == haystack.utf8.count && haystack.utf8.elementsEqual(needle.utf8)
        }
        guard length > 0, length <= Int32.max else {
            return length == 0
        }
        return search(haystack.utf8, for: Array(needle.utf8))
    }

    /// Knuth–Morris–Pratt over `haystack`, for a non-empty `pattern`.
    private static func search(_ haystack: String.UTF8View, for pattern: [UInt8]) -> Bool {
        let failure = failureTable(pattern)
        let first = pattern[0]
        var matched = 0
        for byte in haystack {
            if matched == 0 && byte != first {
                continue
            }
            while matched > 0 && pattern[matched] != byte {
                matched = Int(failure[matched - 1])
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

    /// For each prefix of `pattern`, the length of its longest proper prefix that is also its suffix.
    private static func failureTable(_ pattern: [UInt8]) -> [Int32] {
        var table = [Int32](repeating: 0, count: pattern.count)
        var length = 0
        for position in pattern.indices.dropFirst() {
            while length > 0 && pattern[position] != pattern[length] {
                length = Int(table[length - 1])
            }
            if pattern[position] == pattern[length] {
                length += 1
            }
            table[position] = Int32(truncatingIfNeeded: length)
        }
        return table
    }
}
