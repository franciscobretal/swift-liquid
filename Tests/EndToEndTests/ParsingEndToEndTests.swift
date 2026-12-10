import Foundation
import Liquid
import LiquidTestSupport
import Testing

/// Whole templates through the public API only: `Environment` → `parse`, its errors and its warnings.
@Suite("Parsing end to end")
struct ParsingEndToEndTests {
    private let environment = TestEnvironments.environment(.strict)

    @Test(arguments: [SyntaxMode.strict, .warn, .lax])
    func realisticTemplatesParseInEveryModeWithoutWarnings(mode: SyntaxMode) throws {
        for (name, source) in [("blog/index", Fixtures.blogLayout), ("docs/index", Fixtures.docsIndex)] {
            let template = try TestEnvironments.environment(mode).parse(source, name: name)
            #expect(template.warnings.isEmpty)
            #expect(template.omittedWarningCount == 0)
            #expect(template.name == name)
        }
    }

    @Test func dataDecodedFromJSON() throws {
        let data = try JSONDecoder().decode(LiquidValue.self, from: Data(Fixtures.blogJSON.utf8))
        guard case .object(let globals) = data, case .object(let settings)? = globals["settings"] else {
            Issue.record("expected objects")
            return
        }
        #expect(settings["per_page"] == 10)
        #expect(settings["ratio"] == 1.5)
        #expect(settings["large"] == .double(Double("12345678901234567890") ?? 0))
        guard case .object(let blog)? = globals["blog"], case .array(let articles)? = blog["articles"] else {
            Issue.record("expected articles")
            return
        }
        #expect(articles.count == 2)
        #expect(articles.allSatisfy { $0.isTruthy })
    }

    @Test func errorsReportTheTemplateLineAndColumn() throws {
        let source = Fixtures.blogLayout.replacingOccurrences(of: "{% endunless %}", with: "{% endif %}")
        let error = try #require(parseError(source, name: "blog/index"))
        #expect(error.kind == .syntax)
        #expect(error.message == "'endif' is not a valid delimiter for unless tags. use endunless")
        #expect(error.location?.templateName == "blog/index")
        #expect(error.location?.line == 25)
        #expect(error.location?.column == 5)
        #expect(error.description.hasPrefix("Liquid syntax error (blog/index:25:5): "))
    }

    @Test func errorsInsideExpressionsPointAtTheOffendingToken() throws {
        let error = try #require(parseError("<p>\n  {{ article.title | upcase: , }}</p>"))
        #expect(error.kind == .syntax)
        #expect(error.location?.line == 2)
        #expect(error.location?.column == 30)
        #expect(error.location?.offset == 33)
    }

    @Test func columnsCountUnicodeScalars() throws {
        let error = try #require(parseError("é ü {% endif %}"))
        #expect(error.location?.column == 5)
        #expect(error.location?.offset == 6)
    }

    @Test func undefinedFiltersAcrossModes() throws {
        let source = "{{ article.title | shout }}"
        #expect(parseError(source)?.kind == .undefinedFilter)
        let warned = try TestEnvironments.environment(.warn).parse(source)
        #expect(warned.warnings.map(\.message) == ["Undefined filter 'shout'"])
        #expect(warned.warnings.first?.location?.column == 20)
        #expect(try TestEnvironments.environment(.lax).parse(source).warnings.isEmpty)
    }

    @Test func hostFiltersAndTagsTakePart() throws {
        let initials = Filter(name: "initials") { input, _ in input }
        let environment = try Environment(filters: [initials], tags: [BuildInfoTag.self])
        let source = "{{ article.author | initials: style: 'dotted' }}\n {% build_info compact %}"
        #expect(throws: Never.self) { try environment.parse(source) }
        let error = try #require(parseError("\n  {% build_info verbose %}", in: environment))
        #expect(error.message == "build_info takes 'compact' or nothing")
        #expect(error.location?.line == 2)
        #expect(error.location?.column == 3)
        #expect(parseError("{{ x | initials }}")?.kind == .undefinedFilter)
    }

    @Test func sloppyMarkupIsRecoveredWithWarnings() throws {
        let source = """
            {{ article.title article.author }}
            {% if article.word_count > 10 and %}{% endif %}
            {% for h in article.headings sorted %}{{ h | upcase: }}{% endfor %}
            """
        #expect(parseError(source)?.kind == .syntax)
        #expect(parseError(source, in: TestEnvironments.environment(.lax))?.kind == .syntax)
        let recoverable = source.replacingOccurrences(of: " and %}", with: " junk %}")
        let template = try TestEnvironments.environment(.warn).parse(recoverable, name: "article")
        #expect(template.warnings.map { $0.location?.line } == [1, 2, 3, 3])
        #expect(template.warnings.allSatisfy { $0.location?.templateName == "article" })
    }

    @Test func warningsPastTheCapAreCountedNotKept() throws {
        let source = String(repeating: "{{ a b }}\n", count: 250)
        let template = try TestEnvironments.environment(.warn).parse(source)
        #expect(template.warnings.count == 100)
        #expect(template.omittedWarningCount == 150)
        #expect(template.warnings.last?.location?.line == 100)
    }

    @Test func oneEnvironmentParsesConcurrently() async throws {
        let environment = TestEnvironments.environment(.warn)
        let source = Fixtures.docsIndex + "{{ a b }}"
        let results = await withTaskGroup(of: [String]?.self) { group in
            for index in 0..<32 {
                group.addTask {
                    try? environment.parse(source, name: "docs-\(index)").warnings.map(\.message)
                }
            }
            return await group.reduce(into: []) { $0.append($1) }
        }
        #expect(results.count == 32)
        #expect(Set(results.compactMap { $0 }).count == 1)
        #expect(results.allSatisfy { $0 != nil })
    }

    @Test func limitsAreBreachedByRealisticTemplates() {
        let huge = String(repeating: Fixtures.blogLayout, count: 1_000)
        #expect(parseError(huge)?.kind == .limitExceeded(.sourceBytes))
        let menu =
            String(repeating: "{% for item in menu.items %}<li>{{ item.title }}", count: 200)
            + String(repeating: "</li>{% endfor %}", count: 200)
        #expect(parseError(menu)?.kind == .limitExceeded(.parseDepth))
        let raised = TestEnvironments.environment(limits: LiquidLimits(maxParseDepth: 120, maxRenderDuration: nil))
        let shallower =
            String(repeating: "{% for item in menu.items %}<li>{{ item.title }}", count: 110)
            + String(repeating: "</li>{% endfor %}", count: 110)
        #expect(parseError(shallower) != nil)
        #expect(parseError(shallower, in: raised) == nil)
        let clamped = TestEnvironments.environment(limits: LiquidLimits(maxParseDepth: 250, maxRenderDuration: nil))
        #expect(parseError(menu, in: clamped)?.kind == .limitExceeded(.parseDepth))
    }

    private func parseError(_ source: String, name: String = "", in environment: Environment? = nil) -> LiquidError? {
        do {
            _ = try (environment ?? self.environment).parse(source, name: name)
            return nil
        } catch {
            return error as? LiquidError
        }
    }
}

private struct BuildInfoTag: LiquidTag {
    static let name = "build_info"

    struct Node: LiquidNode {
        let compact: Bool

        func render(into context: inout RenderContext) throws {
            try context.write(.string(compact ? "v1" : "version 1"))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        let option = parser.parseWord()
        guard option == nil || option == "compact", parser.isAtEnd else {
            throw LiquidError(
                kind: .syntax, message: "build_info takes 'compact' or nothing", location: parser.location)
        }
        return Node(compact: option == "compact")
    }
}
