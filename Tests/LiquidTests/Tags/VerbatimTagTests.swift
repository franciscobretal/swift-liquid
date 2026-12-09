import Liquid
import LiquidTestSupport
import Testing

@Suite("raw, comment, doc, inline comments, ifchanged")
struct VerbatimTagTests {
    @Test func raw() throws {
        #expect(try TestEnvironments.dump("{% raw %}{{ x }}{% endraw %}") == #"raw("{{ x }}")"#)
        #expect(
            TestEnvironments.parseError("{% raw x %}{% endraw %}")?.message
                == "Syntax Error in 'raw' - Valid syntax: {% raw %}{% endraw %}")
    }

    @Test func comment() throws {
        #expect(try TestEnvironments.dump("a{% comment %}{% if %}{% endcomment %}b") == #""a" "b""#)
    }

    @Test func doc() throws {
        #expect(try TestEnvironments.dump("{% doc %}Renders a card.{% enddoc %}") == "")
        #expect(
            TestEnvironments.parseError("{% doc x %}{% enddoc %}")?.message
                == "Syntax Error in 'doc' - Valid syntax: {% doc %}{% enddoc %}")
    }

    @Test func inlineComments() throws {
        #expect(try TestEnvironments.dump("a{% # a note %}b") == #""a" "b""#)
        #expect(try TestEnvironments.dump("{%# a note %}") == "")
        #expect(try TestEnvironments.dump("{% # first\n   # second\n\n  #third %}") == "")
    }

    @Test func inlineCommentLinesMustStartWithHash() {
        let error = TestEnvironments.parseError("{% # first\n second %}")
        #expect(
            error?.message == "Syntax error in tag '#' - Each line of comments must be prefixed by the '#' character")
    }

    @Test func ifchanged() throws {
        #expect(try TestEnvironments.dump("{% ifchanged %}{{ a }}{% endifchanged %}") == "ifchanged{{{a}}}")
        #expect(TestEnvironments.parseError("{% ifchanged %}")?.message == "'ifchanged' tag was never closed")
        #expect(
            TestEnvironments.parseError("{% ifchanged %}{% endif %}")?.message
                == "'endif' is not a valid delimiter for ifchanged tags. use endifchanged")
    }
}
