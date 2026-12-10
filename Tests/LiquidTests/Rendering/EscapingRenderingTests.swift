import Liquid
import LiquidTestSupport
import Testing

@Suite("Rendering with escaping")
struct EscapingRenderingTests {
    private let html = Rendering.environment(escaping: .html)
    private let hostile: LiquidValue = #"<script>alert('x' & "y")</script>"#
    private let escaped = "&lt;script&gt;alert(&#39;x&#39; &amp; &quot;y&quot;)&lt;/script&gt;"

    @Test func everyOutputIsEscapedUnderHTML() throws {
        let globals: [String: LiquidValue] = ["v": hostile, "list": [hostile, .safe("<b>")], "o": ["k": "<"]]
        #expect(try Rendering.render("{{ v }}", globals, in: html) == escaped)
        #expect(try Rendering.render("{% echo v %}", globals, in: html) == escaped)
        #expect(try Rendering.render("{% cycle v %}", globals, in: html) == escaped)
        #expect(try Rendering.render("{{ list }}", globals, in: html) == escaped + "<b>")
        #expect(try Rendering.render("{{ o }}", globals, in: html) == "{&quot;k&quot;=&gt;&quot;&lt;&quot;}")
        #expect(try Rendering.render("{% liquid\necho v\n%}", globals, in: html) == escaped)
    }

    @Test func safeValuesTextAndRawAreNotEscaped() throws {
        let globals: [String: LiquidValue] = ["s": .safe("<em>ok</em>")]
        #expect(
            try Rendering.render("<p>{{ s }}</p>{% raw %}<{% endraw %}", globals, in: html) == "<p><em>ok</em></p><")
        let markSafe = Filter(name: "trusted") { input, _ in .safe(input.outputText) }
        let environment = Rendering.environment(escaping: .html, filters: [markSafe])
        #expect(try Rendering.render("{{ '<i>' | trusted }}", in: environment) == "<i>")
    }

    @Test func capturedTextIsEscapedOnce() throws {
        let source = "{% capture c %}{{ v }}<b>{% endcapture %}{{ c }}"
        #expect(try Rendering.render(source, ["v": "&"], in: html) == "&amp;<b>")
        #expect(try Rendering.render(source + "{% if c == '&<b>' %}T{% endif %}", ["v": "&"]) == "&<b>T")
    }

    @Test func noneWritesValuesExactly() throws {
        #expect(try Rendering.render("{{ v }}", ["v": hostile]) == hostile.outputText)
    }

    @Test func escapedBytesCountAgainstTheOutputLimit() {
        let environment = Rendering.environment(
            escaping: .html, limits: LiquidLimits(maxOutputBytes: 8, maxRenderDuration: nil))
        #expect(throws: Never.self) { try Rendering.render("{{ v }}", ["v": "&"], in: environment) }
        let error = Rendering.error("{{ v }}", ["v": "&&"], in: environment)
        #expect(error?.kind == .limitExceeded(.outputBytes))
    }

    @Test func numbersAndMultibyteTextPassThrough() throws {
        #expect(try Rendering.render("{{ n }}{{ t }}", ["n": 1.5, "t": "héllo €"], in: html) == "1.5héllo €")
    }
}
