import Liquid

/// The verbatim block of the Extending article, whose parsing the `TagParser.verbatimBody` documentation shows.
struct HighlightBlock: LiquidBlock {
    static let name = "highlight"
    static let bodyIsVerbatim = true

    struct Node: LiquidNode {
        let language: LiquidExpression
        let code: String

        func render(into context: inout RenderContext) throws {
            try context.write(.safe("<pre class=\"language-"))
            try context.write(try context.evaluate(language))
            try context.write(.safe("\">"))
            try context.write(.string(code))
            try context.write(.safe("</pre>"))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        // {% highlight 'liquid' %}{{ product.title }}{% endhighlight %}
        let language = try parser.parseExpression()
        try parser.expectEnd()
        let code = parser.verbatimBody ?? ""
        // code == "{{ product.title }}"
        return Node(language: language, code: code)
    }
}
