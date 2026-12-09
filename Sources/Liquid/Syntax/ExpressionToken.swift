/// A token of tag or output markup. Offsets index the template source.
struct ExpressionToken {
    let kind: ExpressionTokenKind
    let start: Int
    let end: Int

    var range: Range<Int> { start..<end }
}
