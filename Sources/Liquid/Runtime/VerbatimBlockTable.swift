/// The host's blocks whose body is kept as written (``LiquidBlock/bodyIsVerbatim``), by each name they are
/// registered under, in a form the lexer can match against a tag's name without building a string.
///
/// Every tag the lexer reads is checked against this table once a verbatim block is registered, so the check rules
/// out most names with one bit test, on the name's first byte, before it compares any bytes.
struct VerbatimBlockTable {
    private(set) var entries: [VerbatimBlockEntry] = []
    /// One bit for each first byte of a registered name, low and high bytes folded together: a tag whose first
    /// byte has no bit cannot name a verbatim block, and one that has is compared byte by byte.
    private var firstBytes: UInt64 = 0

    var isEmpty: Bool {
        entries.isEmpty
    }

    mutating func add(_ entry: VerbatimBlockEntry) {
        entries.append(entry)
        firstBytes |= entry.nameBytes.first.map(Self.bit) ?? 0
    }

    /// The position in ``entries`` of the block named by `source[name]`, if one is.
    func index(named name: Range<Int>, in source: [UInt8]) -> Int32? {
        guard let start = name.first, firstBytes & Self.bit(source[start]) != 0 else {
            return nil
        }
        let found = entries.firstIndex { $0.nameBytes.count == name.count && source[name].elementsEqual($0.nameBytes) }
        // Registering 2³¹ names would take far more memory than any process has, so the position always fits.
        return found.map { Int32(clamping: $0) }
    }

    private static func bit(_ byte: UInt8) -> UInt64 {
        1 << UInt64(byte & 63)
    }
}
