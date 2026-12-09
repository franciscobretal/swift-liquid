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
        "{% if %}{% endif %}", "{% if a and %}{% endif %}", "{% if a foo b %}{% endif %}", "{% if , %}{% endif %}",
        "{% if a or and b %}{% endif %}", "{% if a==b junk %}{% endif %}", "{% if a b == c %}{% endif %}",
        "{% if a = %}{% endif %}", "{% unless a junk %}{% endunless %}",
    ])
    func unrecoverableConditionsFailEvenInLaxMode(source: String) {
        #expect(TestEnvironments.parseError(source, .lax)?.kind == .syntax)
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
