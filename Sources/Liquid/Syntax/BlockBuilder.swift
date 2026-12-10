/// A block tag whose body is being parsed: `if`, `for`, `case` and the other tags with an end tag.
///
/// The parser keeps open blocks on an explicit stack instead of recursing, so parsing a block costs heap, not native
/// stack, and the depth limit is checked before each push. Freeing the finished tree still recurses once per level,
/// which is why ``LiquidLimits/maxSafeParseDepth`` bounds block nesting too.
protocol BlockBuilder {
    /// The tag that opened the block, for "never closed" errors.
    var opening: TagHead { get }
    /// The block's name, as in `'if' tag was never closed`.
    var blockName: String { get }

    /// Takes the body just parsed, which ended at `next`, and returns whether `next` closes the block. Throws when
    /// the block does not accept `next`.
    mutating func endSection(_ body: ParsedBody, at next: TagHead, parser: Parser) throws -> Bool

    /// The finished block. Throws when a custom block rejects what it was given.
    func build(parser: Parser) throws -> ParsedNode
}
