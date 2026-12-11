import Liquid

/// `{% probe %}…{% endprobe %}`, kept as written: writes the name it was written with and what
/// ``TagParser/verbatimBody`` held when it was parsed, or `nil`.
struct VerbatimProbeBlock: LiquidBlock {
    static let name = "probe"
    static let bodyIsVerbatim = true

    struct Node: LiquidNode {
        let name: String
        let verbatimBody: String?

        func render(into context: inout RenderContext) throws {
            try context.write(.string("\(name):\(verbatimBody ?? "nil")"))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        Node(name: parser.name, verbatimBody: parser.verbatimBody)
    }
}
