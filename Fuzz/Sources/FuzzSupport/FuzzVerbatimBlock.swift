import Liquid

/// `{% verbatim %}…{% endverbatim %}`: a custom block whose body is kept as written, which it writes as text and
/// renders, so that the fuzzers reach the lexer's reading of a custom verbatim body and its end tag.
struct FuzzVerbatimBlock: LiquidBlock {
    static let name = "verbatim"
    static let bodyIsVerbatim = true

    struct Node: LiquidNode {
        let text: String
        let body: LiquidBody

        func render(into context: inout RenderContext) throws {
            try context.write(.string(text))
            try context.render(body)
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        try parser.expectEnd()
        return Node(text: parser.verbatimBody ?? "", body: parser.body)
    }
}
