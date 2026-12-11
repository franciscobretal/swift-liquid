import LiquidTestSupport
import Testing

@testable import Liquid

/// A host's block whose body is kept as written is lexed as `raw` is: its body runs to the first end tag of the name
/// it was opened with.
@Suite("Verbatim block lexing")
struct VerbatimBlockLexerTests {
    private static let environment = Result {
        try Environment(tags: ["highlight": HighlightBlock.self, "code": HighlightBlock.self, "loud": LoudTag.self])
    }

    private func context(_ source: String) throws -> ParseContext {
        ParseContext(source: Array(source.utf8), templateName: "t", environment: try Self.environment.get())
    }

    private func tokens(_ source: String) throws -> [String] {
        let context = try context(source)
        var lexer = Lexer(context: context)
        var tokens: [String] = []
        while let token = try lexer.next() {
            tokens.append(describe(token.kind, context))
        }
        return tokens
    }

    private func describe(_ kind: TokenKind, _ context: ParseContext) -> String {
        switch kind {
        case .text(let range): "text(\(context.text(range)))"
        case .tag(let name, let markup): "tag(\(context.text(name))|\(context.text(markup)))"
        case .verbatim(let tag, let body, _): "\(tag.name)(\(context.text(body)))"
        case .verbatimBlock(let token):
            "\(token.block.name)@\(context.text(token.name))(\(context.text(token.body))|\(context.text(token.markup)))"
        case .output(let markup): "output(\(context.text(markup)))"
        case .comment: "comment"
        case .liquidStart: "liquid{"
        case .liquidEnd: "}liquid"
        }
    }

    private func lexError(_ source: String) throws -> LiquidError? {
        let context = try context(source)
        var lexer = Lexer(context: context)
        do {
            while try lexer.next() != nil {}
            return nil
        } catch {
            return (error as? ParseFailure).map(context.error)
        }
    }

    @Test func bodyIsKeptAsWritten() throws {
        #expect(
            try tokens("{% highlight %}{{ a }}{% if %}{% endhighlight %}b") == [
                "highlight@highlight({{ a }}{% if %}|)", "text(b)",
            ])
        #expect(try tokens("{% highlight %}{% endhighlight %}") == ["highlight@highlight(|)"])
    }

    @Test func markupIsLeftForTheBlock() throws {
        #expect(try tokens("{% highlight 'liquid' %}x{% endhighlight %}") == ["highlight@highlight(x|'liquid' )"])
    }

    @Test func endsAtTheFirstEndTagWithoutNesting() throws {
        #expect(
            try tokens("{% highlight %}{% highlight %}a{% endhighlight %}b{% endhighlight %}") == [
                "highlight@highlight({% highlight %}a|)", "text(b)", "tag(endhighlight|)",
            ])
    }

    @Test func foreignEndTagsAndUnterminatedDelimitersStayInTheBody() throws {
        let source = "{% highlight %}{{ x {% endraw %}{% endcomment %}{% endcode %}{%endhighlight%}"
        #expect(try tokens(source) == ["highlight@highlight({{ x {% endraw %}{% endcomment %}{% endcode %}|)"])
    }

    @Test func eachNameIsClosedByItsOwnEndTag() throws {
        #expect(
            try tokens("{% code %}{% endhighlight %}{% endcode %}") == ["highlight@code({% endhighlight %}|)"])
    }

    @Test func endTagIsFoundAsRawFindsItsOwn() throws {
        // Shopify's tokenizer reads `{{ x %}` as one token ending with `%}`, whose last `{%` names the end tag.
        #expect(try tokens("{% highlight %}a{{ b {% endhighlight %}c") == ["highlight@highlight(a{{ b |)", "text(c)"])
        #expect(try tokens("{% raw %}a{{ b {% endraw %}c") == ["raw(a{{ b )", "text(c)"])
    }

    @Test func whitespaceControlTrimsOutsideOnly() throws {
        #expect(
            try tokens("a {%- highlight -%} b {%- endhighlight -%} c") == [
                "text(a)", "highlight@highlight( b |)", "text(c)",
            ])
        #expect(try tokens("a {%- raw -%} b {%- endraw -%} c") == ["text(a)", "raw( b )", "text(c)"])
    }

    @Test func rawInsideTheBodyIsText() throws {
        #expect(
            try tokens("{% highlight %}{% raw %}{% endhighlight %}{% endraw %}") == [
                "highlight@highlight({% raw %}|)", "tag(endraw|)",
            ])
        #expect(try tokens("{% raw %}{% highlight %}{% endraw %}") == ["raw({% highlight %})"])
    }

    @Test func commentsDoNotLookInsideCustomBodies() throws {
        // Ruby's `comment` skips only `raw` bodies, so a custom block's end tag inside a comment is not looked for.
        #expect(try tokens("{% comment %}{% highlight %}{% endcomment %}x") == ["comment", "text(x)"])
    }

    @Test func otherTagsAreUnaffected() throws {
        #expect(try tokens("{% loud a %}{% if b %}") == ["tag(loud|a )", "tag(if|b )"])
    }

    @Test func unclosedBodyFailsAtTheOpeningTag() throws {
        let error = try lexError("x\n{% highlight %}{{ a }}{% endhighlight")
        #expect(error?.message == "'highlight' tag was never closed")
        #expect(error?.location?.line == 2)
        #expect(error?.location?.column == 1)
        #expect(try lexError("{% code %}{% endhighlight %}")?.message == "'code' tag was never closed")
    }

    @Test func liquidTagCannotHoldAVerbatimBody() throws {
        #expect(try lexError("{% liquid highlight\nx\nendhighlight %}")?.message == "'highlight' tag was never closed")
        #expect(try lexError("{% liquid code %}")?.message == "'code' tag was never closed")
    }

    @Test func environmentsWithoutVerbatimBlocksLexTheNameAsATag() throws {
        let context = ParseContext(
            source: Array("{% highlight %}".utf8), templateName: "t",
            environment: try Environment(tags: [RepeatBlock.self]))
        var lexer = Lexer(context: context)
        let token = try #require(try lexer.next())
        guard case .tag = token.kind else {
            Issue.record("expected a tag, got \(token.kind)")
            return
        }
    }
}
