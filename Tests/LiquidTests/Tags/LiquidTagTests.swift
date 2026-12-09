import Liquid
import LiquidTestSupport
import Testing

@Suite("liquid")
struct LiquidTagTests {
    @Test func linesAreTags() throws {
        let source = """
            {% liquid
              assign title = article.title | upcase
              if title
                echo title
              else
                echo 'untitled'
              endif
              # done
            %}
            """
        #expect(
            try TestEnvironments.dump(source)
                == #"liquid{assign(title = article.title | upcase) if(title){echo(title)}else{echo("untitled")}}"#
        )
    }

    @Test func blocksMustCloseInsideTheTag() {
        #expect(TestEnvironments.parseError("{% liquid if a %}{% endif %}")?.message == "'if' tag was never closed")
    }

    @Test func endTagsCannotCloseOuterBlocks() {
        #expect(TestEnvironments.parseError("{% if a %}{% liquid endif %}")?.message == "Unknown tag 'endif'")
        #expect(TestEnvironments.parseError("{% liquid else %}")?.message == "Unexpected outer 'else' tag")
    }

    @Test func unknownLineFails() throws {
        let error = try #require(TestEnvironments.parseError("{% liquid\n  echo 1\n  frobnicate x\n%}"))
        #expect(error.message == "Unknown tag 'frobnicate'")
        #expect(error.location?.line == 3)
        #expect(error.location?.column == 3)
    }

    @Test func nestedLiquid() throws {
        #expect(try TestEnvironments.dump("{% liquid liquid echo 1 %}") == "liquid{liquid{echo(1)}}")
    }

    @Test func commentsInside() throws {
        #expect(
            try TestEnvironments.dump("{% liquid\ncomment\n\nnot parsed !\nendcomment\necho 1 %}")
                == "liquid{echo(1)}")
    }
}
