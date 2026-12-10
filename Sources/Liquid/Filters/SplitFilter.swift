/// The `split` filter, and the whitespace splitting `truncatewords` shares with it.
///
/// Pieces are found and charged one at a time, so the array is never larger than the limit allows, and nothing is
/// collected before it is charged.
enum SplitFilter {
    static let split = FilterBuilder.make("split", required: 1) { input, run in
        let text = try run.text(input)
        let separator = try run.text(argument: 0)
        guard !separator.isEmpty else {
            return try characters(of: text, run)
        }
        var pieces = PieceCollector(run)
        let bytes = Array(text.utf8)
        if separator.hasSameBytes(as: " ") {
            try forEachWord(in: bytes) { try pieces.append($0) }
        } else {
            try forEachPiece(of: bytes, separatedBy: BytePattern(separator)) { try pieces.append($0) }
        }
        return .array(pieces.elements)
    }

    /// Calls `body` with each word between runs of whitespace, as Ruby's `split(" ")` finds them, until it returns
    /// `false`.
    static func forEachWord(in bytes: [UInt8], _ body: (ArraySlice<UInt8>) throws -> Bool) rethrows {
        var position = 0
        while position < bytes.count {
            guard !ASCII.isWhitespace(bytes[position]) else {
                position += 1
                continue
            }
            let end = bytes[position...].firstIndex(where: ASCII.isWhitespace) ?? bytes.count
            guard try body(bytes[position..<end]) else {
                return
            }
            position = end
        }
    }

    private static func forEachPiece(
        of bytes: [UInt8], separatedBy search: BytePattern, _ body: (ArraySlice<UInt8>) throws -> Bool
    ) rethrows {
        var start = 0
        while let match = search.firstMatch(in: bytes, from: start) {
            _ = try body(bytes[start..<match])
            start = match + search.needle.count
        }
        _ = try body(bytes[start...])
    }

    private static func characters(of text: String, _ run: FilterRun) throws -> LiquidValue {
        var used = 0
        var characters: [LiquidValue] = []
        for scalar in text.unicodeScalars {
            used = try run.total(used, LiquidValue.assignCost(ofElements: 1) + UTF8.width(scalar))
            characters.append(.string(String(scalar)))
        }
        return .array(characters)
    }
}

/// The pieces `split` returns, charged as they are added. Empty pieces are held back as a count until a non-empty
/// one follows, because Ruby drops the empty pieces at the end.
private struct PieceCollector {
    private let run: FilterRun
    private var used = 0
    private var heldBackEmpty = 0
    private(set) var elements: [LiquidValue] = []

    init(_ run: FilterRun) {
        self.run = run
    }

    mutating func append(_ piece: ArraySlice<UInt8>) throws -> Bool {
        guard !piece.isEmpty else {
            heldBackEmpty += 1
            return true
        }
        let elementCost = LiquidValue.assignCost(ofElements: 1)
        // Clamped rather than checked: a count that large could not be allocated, and the total fails either way.
        used = try run.total(used, min(heldBackEmpty, Int.max / elementCost) * elementCost)
        used = try run.total(used, elementCost + piece.count)
        elements.append(contentsOf: repeatElement(.string(""), count: heldBackEmpty))
        heldBackEmpty = 0
        elements.append(.string(TextScanning.text(piece)))
        return true
    }
}
