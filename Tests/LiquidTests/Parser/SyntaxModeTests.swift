import Liquid
import LiquidTestSupport
import Testing

@Suite("Syntax modes")
struct SyntaxModeTests {
    @Test(arguments: [
        ("{{ foo bar }}", "{{foo}}"),
        ("{{ 'a' 'b' }}", #"{{"a"}}"#),
        ("{{ a | upcase: }}", "{{a | upcase}}"),
        ("{{ a | truncate: 5 6 }}", "{{a | truncate: 5}}"),
        ("{{ a | truncate: 5, 'x' y }}", #"{{a | truncate: 5, "x"}}"#),
        (#"{{ a | append: "x|y" 1 | upcase }}"#, #"{{a | append: "x|y" | upcase}}"#),
        ("{{ a | default: key: 1 ! }}", "{{a | default: key: 1}}"),
        ("{{ a | | upcase }}", "{{a | upcase}}"),
        ("{{ a | 'q' }}", "{{a | !q}}"),
        (#"{{ 'hi' | split:"t"" | remove:"i" | first }}"#, #"{{"hi" | split: "t" | first}}"#),
        (#"{{ a | append: "x }}"#, "{{a | append | !x}}"),
        ("{{ a | append: 'x', }}", #"{{a | append: "x"}}"#),
        ("{{ a.b..c }}", "{{a.b.c}}"),
        ("{{ a[b[c] }}", "{{a.b[c]}}"),
        ("{{ ['x'].y z }}", "{{x.y}}"),
        ("{{ a[0] = }}", "{{a[0]}}"),
        ("{{ 1.2.3 }}", "{{1.2}}"),
        ("{{ 12abc }}", "{{12abc}}"),
        ("{{ -x = }}", "{{-x}}"),
        ("{{ (a..b) junk }}", "{{(a..b)}}"),
        ("{{ (1..b c) d }}", "{{1.b}}"),
        ("{{ ( ..2) x }}", "{{nil}}"),
        ("{{ ,(1..2) }}", "{{(1..2)}}"),
        ("{{ ,(x..'y') }}", #"{{(x.."y")}}"#),
        ("{{ ,(1 2..3) }}", "{{1}}"),
        ("{{ ,() }}", "{{nil}}"),
        ("{{ ,(..) }}", "{{nil}}"),
        ("{{ ]] }}", "{{nil}}"),
        ("{{ , }}", "{{nil}}"),
        ("{{ \"a b\" c }}", #"{{"a b"}}"#),
        ("{{ 'unterminated }}", "{{unterminated}}"),
        ("{{ true false }}", "{{true}}"),
        ("{{ nil = }}", "{{nil}}"),
        ("{{ empty = }}", "{{empty}}"),
        ("{{ x | nope: 1 }}", "{{x | !nope: 1}}"),
        ("{{ a.b? = }}", "{{a.b?}}"),
    ])
    func laxOutputRecovery(source: String, expected: String) throws {
        #expect(try TestEnvironments.dump(source, .lax) == expected)
        #expect(TestEnvironments.parseError(source, .strict) != nil)
    }

    @Test(arguments: [
        ("{% if a == b c %}{% endif %}", "if(a == b){}"),
        ("{% if a==b %}{% endif %}", "if(a == b){}"),
        ("{% if a==b, %}{% endif %}", "if(a.b){}"),
        ("{% if a contains %}{% endif %}", "if(a contains nil){}"),
        ("{% if a == b c and d %}{% endif %}", "if(a == b and d){}"),
        ("{% if 'x y' != z ! or w %}{% endif %}", #"if("x y" != z or w){}"#),
        ("{% unless a == 1 junk %}{% endunless %}", "unless(a == 1){}"),
        ("{% if a %}{% elsif b == 2 3 %}{% endif %}", "if(a){}(b == 2){}"),
    ])
    func laxConditionRecovery(source: String, expected: String) throws {
        #expect(try TestEnvironments.dump(source, .lax) == expected)
    }

    @Test(arguments: [
        "{% if %}{% endif %}", "{% if a and %}{% endif %}", "{% if , %}{% endif %}", "{% if a or and b %}{% endif %}",
    ])
    func unrecoverableConditionsFailEvenInLaxMode(source: String) {
        #expect(TestEnvironments.parseError(source, .lax)?.kind == .syntax)
    }

    /// Shopify reads any run of `[=!<>a-z_]` after the left operand as the operator, and an operator Liquid does not
    /// have is an error only when the comparison is evaluated.
    @Test(arguments: [
        ("{% if a foo b %}{% endif %}", "if(a ?foo b){}", "foo"),
        ("{% if a==b junk %}{% endif %}", "if(a.b ?junk nil){}", "junk"),
        ("{% if a b == c %}{% endif %}", "if(a ?b nil){}", "b"),
        ("{% if a = %}{% endif %}", "if(a ?= nil){}", "="),
        ("{% unless a junk %}{% endunless %}", "unless(a ?junk nil){}", "junk"),
    ])
    func unknownOperatorsParseInLaxModeAndFailWhenEvaluated(source: String, tree: String, spelling: String) throws {
        #expect(try TestEnvironments.dump(source, .lax) == tree)
        let error = try #require(Rendering.error(source, in: Rendering.environment(.lax)))
        #expect(error.kind == .argument)
        #expect(error.message == "Unknown operator \(spelling)")
        #expect(TestEnvironments.parseError(source)?.kind == .syntax)
    }

    /// Ruby evaluates both sides before it looks the operator up, so an error on either side comes first.
    @Test func bothSidesOfAnUnknownOperatorAreEvaluatedFirst() {
        let environment = Rendering.environment(.lax, undefined: .strict)
        #expect(Rendering.error("{% if missing foo 1 %}{% endif %}", in: environment)?.kind == .undefinedVariable)
        #expect(Rendering.error("{% if 1 foo missing %}{% endif %}", in: environment)?.kind == .undefinedVariable)
        #expect(Rendering.error("{% if 1 foo 2 %}{% endif %}", in: environment)?.message == "Unknown operator foo")
    }

    @Test func anUnknownOperatorIsNotEvaluatedWhenTheConditionStopsBeforeIt() throws {
        let source = "{% if true %}a{% elsif true true %}b{% endif %}|{% if x and 1 2 %}c{% else %}d{% endif %}"
        #expect(try Rendering.render(source, in: Rendering.environment(.lax)) == "a|d")
        #expect(
            Rendering.error("{% if false %}{% elsif 1 = 1 %}{% endif %}", in: Rendering.environment(.lax))?.message
                == "Unknown operator =")
    }

    @Test(arguments: [
        ("{% for a in b junk %}{% endfor %}", "for(a in b){}"),
        ("{% for a in b reversed junk %}{% endfor %}", "for(a in b reversed){}"),
        ("{% for a in b limit:2 junk offset:continue %}{% endfor %}", "for(a in b limit: 2 offset: continue){}"),
        ("{% for a in b offset: c x %}{% endfor %}", "for(a in b offset: c){}"),
        ("{% for item-x in b.c[0] ! %}{% endfor %}", "for(item-x in b.c[0]){}"),
        ("{% for a in b other: 1 cols: x %}{% endfor %}", "for(a in b){}"),
        ("{% for a in \"x\"y junk %}{% endfor %}", "for(a in x.y){}"),
    ])
    func laxForRecovery(source: String, expected: String) throws {
        #expect(try TestEnvironments.dump(source, .lax) == expected)
    }

    @Test(arguments: [
        "{% for a b %}{% endfor %}", "{% for %}{% endfor %}", "{% for a in %}{% endfor %}",
        "{% for a inb %}{% endfor %}",
    ])
    func unrecoverableForFails(source: String) {
        #expect(
            TestEnvironments.parseError(source, .lax)?.message
                == "Syntax Error in 'for loop' - Valid syntax: for [item] in [collection]")
    }

    @Test(arguments: [
        ("{% case a b %}{% endcase %}", "case(a){}"),
        ("{% case a %}{% when 1 2 %}{% endcase %}", "case(a){when(1){}}"),
        ("{% case a %}{% when 1 or 2, 3 junk %}{% endcase %}", "case(a){when(1, 2, 3){}}"),
        ("{% case a %}{% when 1 , 'x' or %}{% endcase %}", #"case(a){when(1, "x"){}}"#),
        ("{% case a %}{% when 1 orb %}{% endcase %}", "case(a){when(1){}}"),
        ("{% case a %}{% when 1 ,  %}{% endcase %}", "case(a){when(1){}}"),
    ])
    func laxCaseRecovery(source: String, expected: String) throws {
        #expect(try TestEnvironments.dump(source, .lax) == expected)
    }

    @Test func unrecoverableCaseFails() {
        #expect(
            TestEnvironments.parseError("{% case , %}{% endcase %}", .lax)?.message
                == "Syntax Error in tag 'case' - Valid syntax: case [condition]")
        #expect(
            TestEnvironments.parseError("{% case a %}{% when , %}{% endcase %}", .lax)?.message
                == "Syntax Error in tag 'case' - Valid syntax: {% when [condition] [or condition2...] %}")
    }

    @Test func warnModeRecoversAndRecordsEachRecovery() throws {
        let source = "{{ a b }}\n{% if c == d e %}{% endif %}\n{{ e }}"
        let template = try TestEnvironments.environment(.warn).parse(source, name: "page")
        #expect(ASTDump.template(template) == #"{{a}} "\#n" if(c == d){} "\#n" {{e}}"#)
        #expect(template.warnings.count == 2)
        #expect(template.warnings.map(\.kind) == [.syntax, .syntax])
        #expect(template.warnings.map { $0.location?.line } == [1, 2])
        #expect(template.warnings[0].location?.templateName == "page")
    }

    @Test func warnModeDoesNotDuplicateFilterWarningsWhenItFallsBack() throws {
        let template = try TestEnvironments.environment(.warn).parse("{{ a | nope b }}")
        #expect(ASTDump.template(template) == "{{a | !nope}}")
        #expect(template.warnings.map(\.kind) == [.syntax, .undefinedFilter])
    }

    @Test func strictAndLaxAgreeOnValidMarkup() throws {
        let source =
            "{% for p in products limit: 2 %}{% if p.price > 10 and p.available %}{{ p.title | upcase }}{% endif %}{% endfor %}"
        #expect(try TestEnvironments.dump(source, .lax) == TestEnvironments.dump(source, .strict))
        #expect(try TestEnvironments.environment(.warn).parse(source).warnings.isEmpty)
    }
}
