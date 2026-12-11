/// The host's custom tags and blocks as an environment keeps them, once ``CustomTagNames`` has accepted their names.
struct CustomTags {
    /// Each tag or block by every name it is registered under.
    var byName: [String: any LiquidTag.Type] = [:]
    /// The clauses of each block, by each name the block is registered under.
    var clauseNames: [String: Set<String>] = [:]
    /// The blocks whose body is kept as written (``LiquidBlock/bodyIsVerbatim``), by each name they are registered
    /// under.
    var verbatimBlocks: [String: any LiquidBlock.Type] = [:]
}
