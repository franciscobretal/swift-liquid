/// UTF-8 text a filter builds piece by piece, checked against ``LiquidLimits/maxAssignBytes`` before each piece is
/// added, so a filter never allocates more than the limit whatever its input.
struct FilterTextBuilder {
    /// The call the text is built for, whose limit bounds it.
    let run: FilterRun
    private(set) var bytes: [UInt8] = []

    init(run: FilterRun) {
        self.run = run
    }

    /// The text built so far.
    var string: String {
        String(decoding: bytes, as: UTF8.self)
    }

    /// Appends `piece`, throwing first when the result would be over the limit.
    mutating func append<Piece: Collection>(contentsOf piece: Piece) throws where Piece.Element == UInt8 {
        _ = try run.total(bytes.count, piece.count)
        bytes.append(contentsOf: piece)
    }

    /// Appends `text`.
    mutating func append(_ text: String) throws {
        try append(contentsOf: text.utf8)
    }

    /// Appends one byte.
    mutating func append(byte: UInt8) throws {
        _ = try run.total(bytes.count, 1)
        bytes.append(byte)
    }
}
