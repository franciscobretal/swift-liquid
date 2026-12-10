import Liquid
import LiquidTestSupport
import Testing

/// How filters treat HTML safety when output is escaped: no plain text comes out unescaped, and safe HTML (from
/// `capture` or `escape`) is not escaped a second time.
@Suite("Filters and output escaping")
struct FilterEscapingTests {
    private let html = Rendering.environment(escaping: .html)
    private let shopify = Rendering.environment(escaping: .none)
    private let globals: [String: LiquidValue] = ["user_text": "<i>&</i>", "lines": "a<\nb"]
    private let capture = "{% capture c %}<b>x</b>{% endcapture %}"

    private func html(_ source: String) throws -> String {
        try Rendering.render(capture + source, globals, in: html)
    }

    private func shopify(_ source: String) throws -> String {
        try Rendering.render(capture + source, globals, in: shopify)
    }

    @Test func joiningSafeAndPlainTextEscapesOnlyThePlainText() throws {
        #expect(try html("{{ c | append: user_text }}") == "<b>x</b>&lt;i&gt;&amp;&lt;/i&gt;")
        #expect(try html("{{ c | prepend: user_text }}") == "&lt;i&gt;&amp;&lt;/i&gt;<b>x</b>")
        #expect(
            try html("{{ user_text | escape | append: user_text }}")
                == "&lt;i&gt;&amp;&lt;/i&gt;&lt;i&gt;&amp;&lt;/i&gt;")
        #expect(try html("{{ user_text | append: c }}") == "&lt;i&gt;&amp;&lt;/i&gt;<b>x</b>")
        #expect(try html("{{ c | append: c }}") == "<b>x</b><b>x</b>")
        #expect(try html("{{ user_text | append: '<hr>' }}") == "&lt;i&gt;&amp;&lt;/i&gt;&lt;hr&gt;")
        #expect(
            try html("{% assign parts = c | split: 'x' %}{{ parts | join: user_text }}")
                == "&lt;b&gt;&lt;i&gt;&amp;&lt;/i&gt;&lt;/b&gt;")
    }

    @Test func joinKeepsSafeElementsAndEscapesPlainOnes() throws {
        let globals: [String: LiquidValue] = [
            "items": [.safe("<li>a</li>"), "<li>b</li>"], "safe": [.safe("<br>"), .safe("<hr>")],
        ]
        #expect(try Rendering.render("{{ items | join: '' }}", globals, in: html) == "<li>a</li>&lt;li&gt;b&lt;/li&gt;")
        #expect(try Rendering.render("{{ safe | join }}", globals, in: html) == "<br> <hr>")
        #expect(try Rendering.render("{{ safe | join: '<' }}", globals, in: html) == "<br>&lt;<hr>")
    }

    @Test func filtersThatCanChangeMarkupReturnPlainText() throws {
        #expect(try html("{{ c | replace: 'x', user_text }}") == "&lt;b&gt;&lt;i&gt;&amp;&lt;/i&gt;&lt;/b&gt;")
        #expect(try html("{{ c | remove: '\"' }}") == "&lt;b&gt;x&lt;/b&gt;")
        #expect(try html("{{ c | split: '' | join: user_text }}").hasPrefix("&lt;&lt;i&gt;"))
        #expect(try html("{{ c | truncate: 5 }}") == "&lt;b...")
        #expect(try html("{{ c | slice: 0, 3 }}") == "&lt;b&gt;")
        #expect(try html("{{ c | strip_html }}") == "x")
        #expect(try html("{{ c | url_decode }}") == "&lt;b&gt;x&lt;/b&gt;")
    }

    @Test func caseAndWhitespaceFiltersKeepSafeHTMLSafe() throws {
        #expect(try html("{{ c | upcase }}") == "<B>X</B>")
        #expect(try html("{{ user_text | escape | upcase }}") == "&LT;I&GT;&AMP;&LT;/I&GT;")
        #expect(try html("{{ c | downcase | capitalize | strip }}") == "<b>x</b>")
        #expect(try html("{{ user_text | upcase }}") == "&lt;I&gt;&amp;&lt;/I&gt;")
    }

    @Test func defaultReturnsAValueWithItsOwnSafety() throws {
        #expect(try html("{{ c | default: user_text }}") == "<b>x</b>")
        #expect(try html("{{ missing | default: user_text }}") == "&lt;i&gt;&amp;&lt;/i&gt;")
        #expect(try html("{{ missing | default: c }}") == "<b>x</b>")
    }

    @Test func escapingFiltersEscapeWhateverTheyAreGiven() throws {
        #expect(try html("{{ user_text | escape }}") == "&lt;i&gt;&amp;&lt;/i&gt;")
        #expect(try html("{{ user_text | escape_once | escape_once }}") == "&lt;i&gt;&amp;&lt;/i&gt;")
        #expect(try html("{{ c | escape }}") == "&lt;b&gt;x&lt;/b&gt;")
    }

    @Test func newlineToBRWritesLineBreaksAroundEscapedText() throws {
        #expect(try html("{{ lines | newline_to_br }}") == "a&lt;<br />\nb")
        #expect(try html("{{ lines | escape | newline_to_br }}") == "a&lt;<br />\nb")
        #expect(try shopify("{{ lines | newline_to_br }}") == "a<<br />\nb")
    }

    @Test func withoutEscapingEveryFilterWritesShopifysText() throws {
        #expect(try shopify("{{ c | append: user_text }}") == "<b>x</b><i>&</i>")
        #expect(try shopify("{{ user_text | escape | append: user_text }}") == "&lt;i&gt;&amp;&lt;/i&gt;<i>&</i>")
        #expect(try shopify("{% assign parts = c | split: 'x' %}{{ parts | join: user_text }}") == "<b><i>&</i></b>")
    }

    @Test func assignedResultsKeepTheirSafety() throws {
        let source =
            "{% assign t = user_text | escape %}{% assign joined = c | append: t %}{{ joined }}{{ joined | size }}"
        #expect(try html(source) == "<b>x</b>&lt;i&gt;&amp;&lt;/i&gt;32")
    }

    @Test func caseMappingIntoASCIIDropsSafety() throws {
        let globals: [String: LiquidValue] = ["s": .safe("<ſcript>"), "k": .safe("\u{212A}"), "u": "<ſcript>"]
        #expect(try Rendering.render("{{ s | upcase }}", globals, in: html) == "&lt;SCRIPT&gt;")
        #expect(try Rendering.render("{{ k | downcase }}", globals, in: html) == "k")
        #expect(
            try Rendering.render("{% capture c %}{{ u }}{% endcapture %}{{ c | upcase }}", globals, in: html)
                == "&amp;LT;SCRIPT&amp;GT;")
        #expect(try Rendering.render("{{ s | capitalize }}", globals, in: html) == "&lt;ſcript&gt;")
        #expect(try apply("upcase", .safe("<b>é</b>"), []) == .string("<B>É</B>"))
        #expect(try apply("upcase", .safe("<b>x</b>"), []) == .safe("<B>X</B>"))
    }

    @Test func stripNewlinesReturnsPlainText() throws {
        #expect(try apply("strip_newlines", .safe("<scr\nipt>"), []) == .string("<script>"))
        #expect(
            try Rendering.render("{% capture c %}<b\n>{% endcapture %}{{ c | strip_newlines }}", in: html)
                == "&lt;b&gt;")
        #expect(try apply("strip", .safe(" <b> "), []) == .safe("<b>"))
    }

    @Test func joinsDefaultSeparatorIsPlainText() throws {
        let globals: [String: LiquidValue] = ["tags": ["a&b", "c"]]
        #expect(try Rendering.render("{{ tags | join | url_encode }}", globals, in: html) == "a%26b+c")
        #expect(try Rendering.render("{% assign s = tags | join %}{{ s.size }}", globals, in: html) == "5")
        #expect(try apply("join", ["a", "b"], []) == .string("a b"))
        #expect(
            try apply("join", [.safe("<i>"), .safe("<b>")], [], context: FilterContext(outputEscaping: .html))
                == .safe("<i> <b>"))
    }
}
