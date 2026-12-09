import Liquid
import Testing

/// The samples of the Syntax Modes article.
@Suite("Syntax modes samples")
struct SyntaxModesSampleTests {
    @Test func strictWarnAndLax() throws {
        let strict = Environment()

        do {
            _ = try strict.parse("{{ page.title | shout }}", name: "page")
            Issue.record("expected an undefined filter")
        } catch let error as LiquidError {
            print(error)
            #expect("\(error)" == "Liquid undefined filter error (page:1:17): Undefined filter 'shout'")
            // Liquid undefined filter error (page:1:17): Undefined filter 'shout'
        }

        let warn = Environment(syntax: .warn)
        let template = try warn.parse(
            """
            {{ page.title page.subtitle }}
            {% for section in page.sections limit 3 %}{{ section.heading }}{% endfor %}
            """,
            name: "page"
        )

        for warning in template.warnings {
            print(warning)
        }
        // Liquid syntax error (page:1:15): Expected the end of the markup but found 'page'
        // Liquid syntax error (page:2:39): Expected ':' but found '3'
        #expect(
            template.warnings.map(\.description) == [
                "Liquid syntax error (page:1:15): Expected the end of the markup but found 'page'",
                "Liquid syntax error (page:2:39): Expected ':' but found '3'",
            ])

        let sloppy = String(repeating: "{{ page.title page.subtitle }}\n", count: 250)
        let checked = try warn.parse(sloppy, name: "sloppy")
        // checked.warnings.count is 100, checked.omittedWarningCount is 150
        #expect(checked.warnings.count == 100)
        #expect(checked.omittedWarningCount == 150)

        let lax = Environment(syntax: .lax)
        let recovered = try lax.parse("{{ page.title page.subtitle }}", name: "page")
        // recovered.warnings is empty
        #expect(recovered.warnings.isEmpty)
    }

    @Test func undefinedFiltersAreKeptAndRecordedInWarn() throws {
        let template = try Environment(syntax: .warn).parse("{{ page.title | shout }}")
        #expect(template.warnings.map(\.kind) == [.undefinedFilter])
        #expect(try Environment(syntax: .lax).parse("{{ page.title | shout }}").warnings.isEmpty)
    }

    @Test(arguments: [
        "{% if page.draft and %}x{% endif %}",
        "{% render page.byline %}",
        "{% byline %}",
        "{% if page.draft %}",
        "{{ page.title",
        "{% if page.draft",
    ])
    func whatLaxCannotRecover(source: String) {
        for mode in [SyntaxMode.lax, .warn, .strict] {
            let error = #expect(throws: LiquidError.self) { try Environment(syntax: mode).parse(source) }
            #expect(error?.kind == .syntax)
        }
    }

    @Test func caseIsReadLaxInStrictModeAndRecordedInWarn() throws {
        let source = "{% case page.kind extra %}{% when 'guide' %}g{% endcase %}"
        #expect(throws: Never.self) { try Environment().parse(source) }
        #expect(try Environment(syntax: .warn).parse(source).warnings.count == 1)
    }
}
