import Liquid
import LiquidTestSupport
import Testing

@Suite("if and unless")
struct ConditionalTagTests {
    private let dump = { (source: String) in try TestEnvironments.dump(source) }

    @Test func ifWithElsifAndElse() throws {
        let source = "{% if a %}A{% elsif b == 1 %}B{% elsif c %}C{% else %}D{% endif %}"
        #expect(try dump(source) == #"if(a){"A"}(b == 1){"B"}(c){"C"}else{"D"}"#)
    }

    @Test func unlessWithElse() throws {
        #expect(
            try dump("{% unless a %}x{% elsif b %}y{% else %}z{% endunless %}") == #"unless(a){"x"}(b){"y"}else{"z"}"#)
    }

    @Test func branchesFollowAnElseAsInShopify() throws {
        let source = "{% if a %}1{% else %}2{% elsif b %}3{% else %}4{% endif %}"
        #expect(try dump(source) == #"if(a){"1"}else{"2"}(b){"3"}else{"4"}"#)
    }

    @Test func endTagMarkupIsIgnored() throws {
        #expect(try dump("{% if a %}x{% else ignored %}y{% endif whatever %}") == #"if(a){"x"}else{"y"}"#)
    }

    @Test func branchesKnowWhereTheyStart() throws {
        let template = try TestEnvironments.environment().parse("{% if a %}\n{% else %}x{% endif %}")
        guard case .if(let node) = template.nodes[0] else {
            Issue.record("expected an if")
            return
        }
        #expect(node.sourceOffset == 0)
        #expect(node.branches.map(\.sourceOffset) == [0, 11])
    }

    @Test func unclosedIfReportsTheOpeningTag() throws {
        let error = try #require(TestEnvironments.parseError("x\n  {% if a %}y"))
        #expect(error.message == "'if' tag was never closed")
        #expect(error.location?.line == 2)
        #expect(error.location?.column == 3)
    }

    @Test func wrongEndTagNamesTheRightOne() throws {
        let error = try #require(TestEnvironments.parseError("{% if a %}\n{% endfor %}"))
        #expect(error.message == "'endfor' is not a valid delimiter for if tags. use endif")
        #expect(error.location?.line == 2)
        #expect(
            TestEnvironments.parseError("{% unless a %}{% endif %}")?.message
                == "'endif' is not a valid delimiter for unless tags. use endunless")
    }

    @Test func unknownTagInsideAnIf() {
        #expect(TestEnvironments.parseError("{% if a %}{% when 1 %}{% endif %}")?.message == "Unknown tag 'when'")
        #expect(TestEnvironments.parseError("{% if a %}{% bogus %}{% endif %}")?.message == "Unknown tag 'bogus'")
    }

    @Test func invalidElsifConditionFails() {
        #expect(TestEnvironments.parseError("{% if a %}{% elsif %}{% endif %}")?.kind == .syntax)
    }
}
