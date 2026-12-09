/// The nodes of a body and whether it is blank.
struct ParsedBody {
    var nodes: [Node] = []
    var isBlank = true

    mutating func append(_ parsed: ParsedNode) {
        nodes.append(parsed.node)
        isBlank = isBlank && parsed.isBlank
    }
}
