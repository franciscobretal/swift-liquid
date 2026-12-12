import Liquid

/// `{% code 'language' %}…{% endcode %}`: a block whose body is kept as written, shown as code, escaped as any text
/// written as a string is.
struct CodeBlock: LiquidBlock {
    static let name = "code"
    static let bodyIsVerbatim = true

    struct Node: LiquidNode {
        let language: LiquidExpression
        let code: String

        func render(into context: inout RenderContext) throws {
            let language = try context.evaluate(language)
            try context.write(.safe("<pre><code class=\"language-"))
            try context.write(language)
            try context.write(.safe("\">"))
            try context.write(.string(code))
            try context.write(.safe("</code></pre>"))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        let language = try parser.parseExpression()
        try parser.expectEnd()
        return Node(language: language, code: parser.verbatimBody ?? "")
    }
}
