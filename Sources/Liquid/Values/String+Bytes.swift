extension String {
    /// The longest name the library matches text against, such as a loop field or `size`, in bytes.
    private static let longestKeyword = 16

    /// Whether the two strings hold the same UTF-8 bytes: Ruby's string equality, read once, where `String`'s `==`
    /// compares by canonical equivalence at a cost that grows with the square of a run of combining marks.
    func hasSameBytes(as other: String) -> Bool {
        guard utf8.count == other.utf8.count else {
            return false
        }
        // Strings with the same bytes are equal as `String`s, so a short name that differs, the common case of a
        // search through scopes, is told apart by `String`'s own comparison, which is fastest and costs little on
        // short text whatever it holds.
        if utf8.count <= Self.longestKeyword {
            return self == other && utf8.elementsEqual(other.utf8)
        }
        // Long ASCII text compares byte for byte through `String`'s own comparison.
        guard isASCII, other.isASCII else {
            return utf8.elementsEqual(other.utf8)
        }
        return self == other
    }

    /// The string, to match against the library's own names, such as `size` or a loop field: itself when it is short,
    /// otherwise the empty string, which no such name is. Matching it costs a few comparisons, where matching a long
    /// run of combining marks would first normalise all of it. `String`'s comparison is byte for byte here: those
    /// names are lowercase ASCII letters, digits and underscores, and no other text is canonically equivalent to one.
    var asKeyword: String {
        utf8.count <= Self.longestKeyword ? self : ""
    }

    /// Whether every byte is ASCII, so `String` hashes and compares it byte for byte: each scalar is then one byte.
    /// The standard library counts scalars in one optimised pass, even in a debug build of this library.
    var isASCII: Bool {
        unicodeScalars.count == utf8.count
    }
}
