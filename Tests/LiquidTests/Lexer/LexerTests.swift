import Testing

@testable import Liquid

@Suite("Lexer")
struct LexerTests {
    private func context(_ source: String) -> ParseContext {
        ParseContext(source: Array(source.utf8), templateName: "t", environment: Environment())
    }

    private func lex(_ context: ParseContext) throws -> [Token] {
        var lexer = Lexer(context: context)
        var tokens: [Token] = []
        while let token = try lexer.next() {
            tokens.append(token)
        }
        return tokens
    }

    private func tokens(_ source: String) throws -> [String] {
        let context = context(source)
        return try lex(context).map { describe($0.kind, context.source) }
    }

    private func describe(_ kind: TokenKind, _ bytes: [UInt8]) -> String {
        func text(_ range: Range<Int>) -> String { String(decoding: bytes[range], as: UTF8.self) }
        switch kind {
        case .text(let range): return "text(\(text(range)))"
        case .output(let markup): return "output(\(text(markup)))"
        case .tag(let name, let markup): return "tag(\(text(name))|\(text(markup)))"
        case .verbatim(let tag, let body, let markup): return "\(tag.name)(\(text(body))|\(text(markup)))"
        case .verbatimBlock(let block): return "\(text(block.name))(\(text(block.body))|\(text(block.markup)))"
        case .comment: return "comment"
        case .liquidStart: return "liquid{"
        case .liquidEnd: return "}liquid"
        }
    }

    private func lexError(_ source: String) -> LiquidError? {
        let context = context(source)
        do {
            _ = try lex(context)
            return nil
        } catch {
            return (error as? ParseFailure).map(context.error)
        }
    }

    @Test func splitsTextOutputAndTags() throws {
        #expect(
            try tokens("a {{ b }} c {% if d %}e{% endif %}") == [
                "text(a )", "output( b )", "text( c )", "tag(if|d )", "text(e)", "tag(endif|)",
            ])
    }

    @Test func emptySourceHasNoTokens() throws {
        #expect(try tokens("") == [])
    }

    @Test func plainTextIsOneToken() throws {
        #expect(try tokens("just { text } here %}") == ["text(just { text } here %})"])
    }

    @Test func braceAtEndIsText() throws {
        #expect(try tokens("a{") == ["text(a{)"])
    }

    @Test func whitespaceControlTrimsAdjacentText() throws {
        #expect(try tokens("a \n {{- b -}} \n c") == ["text(a)", "output( b )", "text(c)"])
        #expect(try tokens("a  {%- if x -%}  b") == ["text(a)", "tag(if|x )", "text(b)"])
    }

    @Test func whitespaceControlRemovesTextThatBecomesEmpty() throws {
        #expect(try tokens("  {{- a }}") == ["output( a )"])
        #expect(try tokens("{{ a -}}   ") == ["output( a )"])
    }

    @Test func trimRightOnlyAppliesToTheNextToken() throws {
        #expect(try tokens("{{ a -}}{{ b }}  c") == ["output( a )", "output( b )", "text(  c)"])
    }

    @Test func trimLeftDoesNotReachPastATag() throws {
        #expect(try tokens("a {{ b }}{{- c }}") == ["text(a )", "output( b )", "output( c )"])
    }

    @Test func dashAloneTrimsBothSides() throws {
        #expect(try tokens(" a {{-}} b ") == ["text( a)", "output()", "text(b )"])
    }

    @Test func dashInsideMarkupIsKept() throws {
        #expect(try tokens("{{ a-b }}") == ["output( a-b )"])
        #expect(try tokens("{{ -1 }}") == ["output( -1 )"])
    }

    @Test func tagNameIsAWordOrHash() throws {
        #expect(try tokens("{%if x%}") == ["tag(if|x)"])
        #expect(try tokens("{%# note %}") == ["tag(#|note )"])
        #expect(try tokens("{% if(x) %}") == ["tag(if|(x) )"])
    }

    @Test func outputEndsAtTheFirstClosingBrace() throws {
        #expect(lexError("{{ a } }}")?.message == "Variable '{{' was not properly terminated with '}}'")
    }

    @Test func unterminatedOutputAndTagFail() throws {
        #expect(lexError("x {{ a")?.kind == .syntax)
        #expect(lexError("x {% if a")?.message == "Tag '{%' was not properly terminated with '%}'")
        #expect(lexError("{{ a }")?.kind == .syntax)
    }

    @Test func tagWithoutNameFails() throws {
        #expect(lexError("{% %}")?.message == "Tag '{%' has no name")
        #expect(lexError("{%- -%}")?.kind == .syntax)
        #expect(lexError("{% !x %}")?.kind == .syntax)
    }

    @Test func rawBodyIsVerbatim() throws {
        #expect(try tokens("{% raw %}{{ a }}{% if %}{% endraw %}b") == ["raw({{ a }}{% if %}|)", "text(b)"])
    }

    @Test func rawKeepsUnterminatedDelimitersAndForeignEndTags() throws {
        #expect(try tokens("{% raw %}{{ x {% endif %}{%endraw%}") == ["raw({{ x {% endif %}|)"])
    }

    @Test func rawWhitespaceControlTrimsOutsideOnly() throws {
        #expect(try tokens("a {%- raw -%} b {%- endraw -%} c") == ["text(a)", "raw( b |)", "text(c)"])
    }

    @Test func rawKeepsItsMarkupForTheParser() throws {
        #expect(try tokens("{% raw x %}{% endraw %}") == ["raw(|x )"])
    }

    @Test func unclosedRawFails() throws {
        #expect(lexError("{% raw %}abc")?.message == "'raw' tag was never closed")
        #expect(lexError("{% raw %}{% endraw")?.message == "'raw' tag was never closed")
    }

    @Test func commentSkipsItsBodyWithoutParsingIt() throws {
        #expect(try tokens("a{% comment %}{{ x {% if %}{% endcomment %}b") == ["text(a)", "comment", "text(b)"])
    }

    @Test func commentsNest() throws {
        let source = "{% comment %}{% comment %}{% endcomment %}x{% endcomment %}y"
        #expect(try tokens(source) == ["comment", "text(y)"])
    }

    @Test func commentSkipsRawBodies() throws {
        #expect(try tokens("{% comment %}{% raw %}{% endcomment %}{% endraw %}{% endcomment %}") == ["comment"])
    }

    @Test func commentWhitespaceControl() throws {
        #expect(try tokens("a {%- comment -%} x {%- endcomment -%} b") == ["text(a)", "comment", "text(b)"])
    }

    @Test func unclosedCommentFails() throws {
        #expect(lexError("{% comment %}{% comment %}{% endcomment %}")?.message == "'comment' tag was never closed")
        #expect(lexError("{% comment %}{% endcomment")?.kind == .syntax)
        #expect(lexError("{% comment %}{% raw %}")?.message == "'raw' tag was never closed")
    }

    @Test func outputThatMeetsATagBeforeClosingIsUnterminated() throws {
        #expect(lexError("{{ a {% b }}")?.message == "Variable '{{' was not properly terminated with '}}'")
        #expect(lexError("{{ a {% b %}")?.kind == .syntax)
        #expect(lexError("{{ {a} }}")?.kind == .syntax)
        #expect(try tokens("{{ {a}} }}") == ["output( {a)", "text( }})"])
    }

    @Test func commentBodiesAreReadAsShopifyTokenizesThem() throws {
        #expect(lexError("{% comment %}{{ {%- endcomment %}")?.message == "'comment' tag was never closed")
        #expect(lexError("{% comment %}{% assign a = 1{% endcomment %}")?.message == "'comment' tag was never closed")
        #expect(try tokens("{% comment %}{{ x }}{% endcomment %}") == ["comment"])
        #expect(try tokens("{% comment %}{{ x %}{% endcomment %}") == ["comment"])
        #expect(try tokens("{% comment %}{%- endcomment-%} a") == ["comment", "text(a)"])
    }

    @Test func verbatimBodiesCloseOnTheLastTagNameInAToken() throws {
        #expect(try tokens("{% raw %}{{ {% endraw %}") == ["raw({{ |)"])
        #expect(try tokens("{% raw %}{%endraw{%endraw%}") == ["raw({%endraw|)"])
        #expect(try tokens("{% raw %}{%endraw{%-  x %}{% endraw %}") == ["raw({%endraw{%-  x %}|)"])
        #expect(try tokens("{% doc %}{{ {% enddoc -%} a") == ["doc({{ |)", "text(a)"])
        #expect(lexError("{% raw %}{%endraw x")?.message == "'raw' tag was never closed")
        #expect(lexError("{% raw %}{{ x")?.message == "'raw' tag was never closed")
        #expect(lexError("{% raw %}{{ x {% endraw")?.message == "'raw' tag was never closed")
    }

    /// Shopify's tokenizer looks for `{%` only after a `{{`, so `{{% endraw %}` is an output token cut at its first
    /// `}`; it still ends with `%}`, so it closes the body, which keeps the `{` before the `{%`.
    @Test func anOutputTokenEndingWithATagEndClosesAVerbatimBody() throws {
        #expect(try tokens("{% raw %}{{% endraw %}a") == ["raw({|)", "text(a)"])
        #expect(try tokens("{% raw %}{{%- endraw -%} a") == ["raw({|)", "text(a)"])
        #expect(try tokens("{% doc %}x{{% enddoc %}") == ["doc(x{|)"])
        #expect(try tokens("{% raw %}{{ x %}}{% endraw %}") == ["raw({{ x %}}|)"])
        #expect(try tokens("{% raw %}{{% other %}{% endraw %}") == ["raw({{% other %}|)"])
        #expect(lexError("{% raw %}{{% endraw }}")?.message == "'raw' tag was never closed")
    }

    @Test func docBodyIsVerbatim() throws {
        #expect(try tokens("{% doc %} @param x {% enddoc %}") == ["doc( @param x |)"])
    }

    @Test func nestedDocFails() throws {
        #expect(
            lexError("{% doc %}{% doc %}{% enddoc %}")?.message
                == "Syntax Error in 'doc' - Nested doc tags are not allowed")
        #expect(lexError("{% doc %}")?.message == "'doc' tag was never closed")
    }

    @Test func liquidTagLinesBecomeTags() throws {
        let source = "{% liquid\n  assign a = 1\n\n  if a\n    echo a\n  endif\n%}"
        #expect(
            try tokens(source) == [
                "liquid{", "tag(assign|a = 1)", "tag(if|a)", "tag(echo|a)", "tag(endif|)", "}liquid",
            ])
    }

    @Test func emptyLiquidTag() throws {
        #expect(try tokens("{% liquid %}") == ["liquid{", "}liquid"])
    }

    @Test func liquidTagCommentsAndInlineComments() throws {
        let source = "{% liquid\n# note\ncomment\nanything { here\ncomment\nendcomment\nendcomment\necho 1\n%}"
        #expect(try tokens(source) == ["liquid{", "tag(#|note)", "comment", "tag(echo|1)", "}liquid"])
    }

    @Test func liquidTagUnclosedCommentAndRawFail() throws {
        #expect(lexError("{% liquid comment\necho 1 %}")?.message == "'comment' tag was never closed")
        #expect(lexError("{% liquid raw\nx\nendraw %}")?.message == "'raw' tag was never closed")
        #expect(lexError("{% liquid doc\nx %}")?.message == "'doc' tag was never closed")
        #expect(lexError("{% liquid comment\nraw\n %}")?.message == "'raw' tag was never closed")
    }

    @Test func nestedLiquidOnOneLine() throws {
        #expect(
            try tokens("{% liquid liquid echo 1 %}") == ["liquid{", "liquid{", "tag(echo|1)", "}liquid", "}liquid"])
        #expect(try tokens("{% liquid liquid %}") == ["liquid{", "liquid{", "}liquid", "}liquid"])
        #expect(lexError("{% liquid liquid comment %}")?.message == "'comment' tag was never closed")
    }

    @Test func liquidLineWithoutAWordNameKeepsItsFirstRun() throws {
        #expect(try tokens("{% liquid\n!x y\n%}") == ["liquid{", "tag(!x|y)", "}liquid"])
    }

    @Test func tokensCarryTheirOffsets() throws {
        let context = context("é\n  {{ a }}\n{% if b %}")
        let tokens = try lex(context)
        #expect(tokens.map(\.offset) == [0, 5, 12, 13])
        #expect(tokens.map { context.location(at: $0.offset).line } == [1, 2, 2, 3])
        #expect(tokens.map { context.location(at: $0.offset).column } == [1, 3, 10, 1])
    }

    @Test func liquidLinesHaveTheirOwnOffsets() throws {
        let context = context("{% liquid\n  echo 1\n    echo 2 %}")
        let tokens = try lex(context)
        #expect(tokens.map { context.location(at: $0.offset).line } == [1, 2, 3, 1])
        #expect(context.location(at: tokens[2].offset).column == 5)
    }

    @Test func tokensAreHandedOutOneDelimiterAtATime() throws {
        var lexer = Lexer(context: context("a {{ b }} c {% liquid echo 1\necho 2 %} d"))
        #expect(try lexer.next()?.offset == 0)
        #expect(lexer.pending.count == 2)
        #expect(try lexer.next()?.offset == 2)
        #expect(try lexer.next()?.offset == 9)
        #expect(lexer.pending.count == 5)
    }

    @Test func errorLocationsPointAtTheDelimiter() throws {
        let location = try #require(lexError("ab\n  {{ x")?.location)
        #expect(location.line == 2)
        #expect(location.column == 3)
        #expect(location.offset == 5)
    }
}
