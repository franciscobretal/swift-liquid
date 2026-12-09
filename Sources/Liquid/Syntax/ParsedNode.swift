/// A node and whether it is *blank*: whitespace, or a tag that outputs nothing.
///
/// Shopify drops the whitespace-only text of a block whose bodies are all blank, so that a block of assignments
/// laid out on several lines renders nothing.
struct ParsedNode {
    let node: Node
    let isBlank: Bool
}
