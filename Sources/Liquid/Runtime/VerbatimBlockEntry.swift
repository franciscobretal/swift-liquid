/// A host's block whose body is kept as written, under one of the names it is registered under.
struct VerbatimBlockEntry {
    let name: String
    /// The name's bytes, which the lexer compares a tag's name with.
    let nameBytes: [UInt8]
    /// The bytes of `end` and the name, which close the body.
    let endNameBytes: [UInt8]
    let block: any LiquidBlock.Type

    init(name: String, block: any LiquidBlock.Type) {
        self.name = name
        nameBytes = Array(name.utf8)
        endNameBytes = Array(("end" + name).utf8)
        self.block = block
    }
}
