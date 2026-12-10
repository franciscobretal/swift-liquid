/// A `render` partial and the names its isolated scope starts with: analysing it again with the same names finds
/// the same entries, so it is analysed once.
struct RenderedScope: Hashable {
    let name: ByteKey
    let names: Set<String>
}
