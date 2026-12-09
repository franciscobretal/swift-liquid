import Liquid
import LiquidTestSupport
import Testing

/// Shopify drops whitespace-only text from blocks whose bodies output nothing.
@Suite("Blank bodies")
struct BlankBodyTests {
    @Test func blankBlocksLoseTheirWhitespace() throws {
        #expect(try TestEnvironments.dump("{% if a %}\n  {% assign b = 1 %}\n{% endif %}") == "if(a){assign(b = 1)}")
        #expect(
            try TestEnvironments.dump("{% for a in b %} {% comment %}x{% endcomment %} {% endfor %}")
                == "for(a in b){}")
        #expect(try TestEnvironments.dump("{% unless a %} {% else %} {% endunless %}") == "unless(a){}else{}")
        #expect(
            try TestEnvironments.dump("{% case a %} {% when 1 %} {% else %} {% endcase %}")
                == "case(a){when(1){} else{}}")
        #expect(try TestEnvironments.dump("{% ifchanged %} {% endifchanged %}") == "ifchanged{}")
        #expect(try TestEnvironments.dump("{% tablerow a in b %} {% endtablerow %}") == "tablerow(a in b){}")
        #expect(try TestEnvironments.dump("{% for a in b %} {% else %} {% endfor %}") == "for(a in b){}else{}")
    }

    @Test func blanknessPropagatesThroughNestedBlocks() throws {
        let source =
            "{% if a %} {% if b %} {% capture c %}x{% endcapture %} {% endif %} {% doc %}d{% enddoc %} {% endif %}"
        #expect(try TestEnvironments.dump(source) == #"if(a){if(b){capture(c){"x"}}}"#)
    }

    @Test func anyOutputKeepsAllWhitespace() throws {
        #expect(
            try TestEnvironments.dump("{% if a %} {{ b }} {% else %} {% endif %}") == #"if(a){" " {{b}} " "}else{" "}"#)
        #expect(try TestEnvironments.dump("{% if a %} x {% endif %}") == #"if(a){" x "}"#)
        #expect(
            try TestEnvironments.dump("{% if a %} {% raw %}r{% endraw %} {% endif %}") == #"if(a){" " raw("r") " "}"#)
        #expect(
            try TestEnvironments.dump("{% if a %} {% increment n %} {% endif %}") == #"if(a){" " increment(n) " "}"#)
    }

    @Test func emptyRawIsBlank() throws {
        #expect(try TestEnvironments.dump("{% if a %} {% raw %}{% endraw %} {% endif %}") == #"if(a){raw("")}"#)
    }

    @Test func liquidTagsAreBlankWhenTheirLinesAre() throws {
        #expect(
            try TestEnvironments.dump("{% if a %} {% liquid assign b = 1 %} {% endif %}")
                == "if(a){liquid{assign(b = 1)}}")
        #expect(
            try TestEnvironments.dump("{% if a %} {% liquid echo b %} {% endif %}")
                == #"if(a){" " liquid{echo(b)} " "}"#)
    }

    @Test func theDocumentRootKeepsItsWhitespace() throws {
        #expect(try TestEnvironments.dump(" {% assign a = 1 %} ") == #"" " assign(a = 1) " ""#)
    }
}
