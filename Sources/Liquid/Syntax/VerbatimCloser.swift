/// What ends a body kept as written: the end tag to find, and a tag that may not appear before it.
struct VerbatimCloser {
    /// The name of the block, for errors.
    let name: String
    /// The name of the end tag, such as `endraw`.
    let endName: [UInt8]
    /// The tag that may not appear inside the body, if any.
    let forbiddenNested: [UInt8]?
}
