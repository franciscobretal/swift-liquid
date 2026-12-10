extension String {
    /// The longest name the library matches text against, such as a loop field or `size`, in bytes.
    private static let longestKeyword = 16

    /// Whether the two strings hold the same UTF-8 bytes: Ruby's string equality, read once, where `String`'s `==`
    /// compares by canonical equivalence at a cost that grows with the square of a run of combining marks.
    func hasSameBytes(as other: String) -> Bool {
        guard utf8.count == other.utf8.count else {
            return false
        }
        // ASCII text is its own normal form, so `String` compares two ASCII strings byte for byte, at once when
        // they are short.
        if isASCII, other.isASCII {
            return self == other
        }
        // Strings with the same bytes are equal as `String`s, so short text that differs is told apart by
        // `String`'s own comparison, which costs little on short text whatever it holds.
        if utf8.count <= Self.longestKeyword, self != other {
            return false
        }
        return utf8.elementsEqual(other.utf8)
    }

    /// The string, to match against the library's own names, such as `size` or a loop field: itself when it is short,
    /// otherwise the empty string, which no such name is. Matching it costs a few comparisons, where matching a long
    /// run of combining marks would first normalise all of it. `String`'s comparison is byte for byte here: those
    /// names are lowercase ASCII letters, digits and underscores, and no other text is canonically equivalent to one.
    var asKeyword: String {
        utf8.count <= Self.longestKeyword ? self : ""
    }

    /// Whether every byte is ASCII, so `String` hashes and compares it byte for byte. A scalar outside ASCII takes
    /// more UTF-8 bytes than UTF-16 units, so the two counts agree only for ASCII text. A string records whether it
    /// is ASCII when it is made, and then both counts take constant time; other text is counted in one pass by the
    /// standard library, which is optimised even in a debug build of this library.
    var isASCII: Bool {
        utf8.count == utf16.count
    }
}
