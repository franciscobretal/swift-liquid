import Liquid
import LiquidTestSupport
import Testing

@Suite("Parser errors")
struct ParserErrorTests {
    @Test(arguments: [
        ("{% bogus %}", "Unknown tag 'bogus'"),
        ("{% endif %}", "Unknown tag 'endif'"),
        ("{% endraw %}", "Unknown tag 'endraw'"),
        ("{% else %}", "Unexpected outer 'else' tag"),
        ("{% elsif a %}", "Unexpected outer 'elsif' tag"),
        ("{% when a %}", "Unexpected outer 'when' tag"),
    ])
    func strayAndUnknownTagsFailInEveryMode(source: String, message: String) {
        for mode in [SyntaxMode.strict, .warn, .lax] {
            #expect(TestEnvironments.parseError(source, mode)?.message == message)
        }
    }

    @Test func errorsCarryTheTemplateNameAndPosition() throws {
        let error = try #require(TestEnvironments.parseError("ok\n\nok {% bogus %}"))
        #expect(error.kind == .syntax)
        #expect(error.location == TemplateLocation(templateName: "test", line: 3, column: 4, offset: 7))
    }

    @Test func textAndOutputParse() throws {
        let template = try TestEnvironments.environment().parse("Hello, {{ user.name }}!", name: "greeting")
        #expect(template.name == "greeting")
        #expect(ASTDump.template(template) == #""Hello, " {{user.name}} "!""#)
    }
}
