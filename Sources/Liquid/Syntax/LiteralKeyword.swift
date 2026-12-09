/// The words that stand for literals rather than variables when written alone: `true`, `false`, `nil`, `null`,
/// `empty` and `blank`.
enum LiteralKeyword {
    private static let table: [(bytes: [UInt8], expression: Expression)] = [
        (Keyword.trueLiteral, .literal(.bool(true))), (Keyword.falseLiteral, .literal(.bool(false))),
        (Keyword.nilLiteral, .literal(.null)), (Keyword.null, .literal(.null)),
        (Keyword.empty, .empty), (Keyword.blank, .blank),
    ]

    /// The literal `range` spells in `source`, if it spells one.
    static func expression(_ range: Range<Int>, in source: [UInt8]) -> Expression? {
        table.first { $0.bytes.count == range.count && source[range].elementsEqual($0.bytes) }?.expression
    }
}
