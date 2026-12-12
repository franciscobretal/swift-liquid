import Liquid

/// `{% highlight language %}code{% endhighlight %}`: a block whose body is kept as written. It writes the language,
/// if any, in brackets, then renders its body, which writes the code as it is.
struct HighlightBlock: LiquidBlock {
    static let name = "highlight"
    static let bodyIsVerbatim = true

    struct Node: LiquidNode {
        let language: LiquidExpression?
        let body: LiquidBody

        func render(into context: inout RenderContext) throws {
            if let language {
                try context.write(.string("[\(try context.evaluate(language).text)]"))
            }
            try context.render(body)
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        let language = parser.isAtEnd ? nil : try parser.parseExpression()
        try parser.expectEnd()
        return Node(language: language, body: parser.body)
    }
}
