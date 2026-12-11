/// A host's block whose body is kept as written, as the lexer found it. Ranges are byte offsets into the source.
struct VerbatimBlockToken {
    /// The block, as the environment registered it under the name written.
    let block: any LiquidBlock.Type
    /// The name the block is written with.
    let name: Range<Int>
    /// The opening tag's markup.
    let markup: Range<Int>
    /// The body, up to the `{%` of the end tag.
    let body: Range<Int>
}
