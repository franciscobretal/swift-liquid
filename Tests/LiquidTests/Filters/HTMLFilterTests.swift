import Liquid
import LiquidTestSupport
import Testing

@Suite("HTML filters")
struct HTMLFilterTests {
    @Test func escapeReturnsSafeHTML() throws {
        #expect(
            try apply("escape", "<p class=\"a\">It's & more</p>", [])
                == .safe(
                    "&lt;p class=&quot;a&quot;&gt;It&#39;s &amp; more&lt;/p&gt;"))
        #expect(try apply("h", "<b>", []) == .safe("&lt;b&gt;"))
        #expect(try apply("escape", 5, []) == .safe("5"))
        #expect(try apply("escape", .null, []) == .null)
        #expect(try apply("escape", .safe("&amp;"), []) == .safe("&amp;amp;"))
        #expect(try apply("escape", "日本", []) == .safe("日本"))
    }

    @Test func escapeOnceLeavesEntitiesAlone() throws {
        #expect(try apply("escape_once", "&lt;p&gt;test&lt;/p&gt;<p>", []) == .safe("&lt;p&gt;test&lt;/p&gt;&lt;p&gt;"))
        #expect(
            try apply("escape_once", "&#39; &#x27; & &; &amp &1;", [])
                == .safe(
                    "&#39; &amp;#x27; &amp; &amp;; &amp;amp &amp;1;"))
        #expect(try apply("escape_once", "&", []) == .safe("&amp;"))
        #expect(try apply("escape_once", "&#;", []) == .safe("&amp;#;"))
        #expect(try apply("escape_once", .null, []) == .safe(""))
    }

    @Test func stripHTML() throws {
        #expect(try apply("strip_html", "<div id='a'>test</div>", []) == "test")
        #expect(try apply("strip_html", "<div\nclass='x'>test</div>", []) == "test")
        #expect(try apply("strip_html", "<!-- a \n b -->test", []) == "test")
        #expect(try apply("strip_html", "<script type='t'>document.write('<b>');</script>x", []) == "x")
        #expect(try apply("strip_html", "<style>p { }</style>y", []) == "y")
        #expect(try apply("strip_html", "a <b>bold</b> &amp; c", []) == "a bold &amp; c")
        #expect(try apply("strip_html", "1 < 2 and 3 > 2", []) == "1  2")
        #expect(try apply("strip_html", "a < b", []) == "a < b")
        #expect(try apply("strip_html", "<script>never closed <b>x</b>", []) == "never closed x")
        #expect(try apply("strip_html", "<!-->x-->y", []) == "y")
        #expect(try apply("strip_html", .safe("<b>x</b>"), []) == .string("x"))
        #expect(try apply("strip_html", 5, []) == "5")
    }

    @Test func newlineToBR() throws {
        #expect(try apply("newline_to_br", "a\nb\r\nc\rd", []) == .string("a<br />\nb<br />\nc\rd"))
        #expect(try apply("newline_to_br", .safe("a&amp;\nb"), []) == .safe("a&amp;<br />\nb"))
        #expect(try apply("newline_to_br", .null, []) == "")
    }

    @Test func argumentCounts() {
        for name in ["escape", "h", "escape_once", "strip_html", "newline_to_br"] {
            #expect(failure(name, "a", [1])?.message == "wrong number of arguments (given 2, expected 1)")
        }
    }

    @Test func escapingIsBoundedByTheLimit() {
        let context = FilterHarness.limited(10)
        #expect(failure("escape", "<<<", [], context: context)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("escape", "<<", [], context: context) == nil)
        #expect(failure("escape_once", "<<<", [], context: context)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("newline_to_br", "\n\n", [], context: context)?.kind == .limitExceeded(.assignBytes))
    }

    @Test func hostileMarkupTakesLinearTime() {
        for unit in ["<script", "<", "<!--", "<style", "&aaaa"] {
            let small = String(repeating: unit, count: 2_000)
            let large = String(repeating: unit, count: 16_000)
            let name = unit.hasPrefix("&") ? "escape_once" : "strip_html"
            let times = Scaling.bestTimes(
                runs: 3, small: { _ = try? apply(name, .string(small), []) },
                large: { _ = try? apply(name, .string(large), []) })
            #expect(times.large / max(times.small, .microseconds(200)) < 30, "\(unit)")
        }
    }
}
