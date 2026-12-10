extension String {
    /// The longest name the library matches text against, such as a loop field or `size`, in bytes.
    private static let longestKeyword = 16

    /// Whether the two strings hold the same UTF-8 bytes: Ruby's string equality, read once, where `String`'s `==`
    /// compares by canonical equivalence at a cost that grows with the square of a run of combining marks.
    func hasSameBytes(as other: String) -> Bool {
        guard utf8.count == other.utf8.count else {
            return false
        }
        // Long ASCII text compares byte for byte through `String`'s own comparison, which is fastest.
        guard utf8.count > Self.longestKeyword, isASCII, other.isASCII else {
            return utf8.elementsEqual(other.utf8)
        }
        return self == other
    }

    /// The string, to match against the library's own names, such as `size` or a loop field: itself when it is short
    /// ASCII text, otherwise the empty string, which no such name is. Matching it costs a few byte comparisons, where
    /// matching a long run of combining marks would first normalise all of it.
    var asKeyword: String {
        utf8.count <= Self.longestKeyword && utf8.allSatisfy { $0 < 0x80 } ? self : ""
    }

    /// Whether every byte is ASCII, so `String` hashes and compares it byte for byte: each scalar is then one byte.
    /// The standard library counts scalars in one optimised pass, even in a debug build of this library.
    var isASCII: Bool {
        unicodeScalars.count == utf8.count
    }
}
