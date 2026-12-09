import Liquid
import Testing

/// The samples in the `///` comments of public symbols.
@Suite("Symbol documentation samples")
struct SymbolDocumentationSampleTests {
    @Test func environment() throws {
        let environment = Environment(limits: LiquidLimits(maxSourceBytes: 64 * 1024), syntax: .warn)
        let template = try environment.parse("{{ page.title }}", name: "docs/title")
        #expect(template.name == "docs/title")
        #expect(environment.syntax == .warn)
    }

    @Test func filter() throws {
        let initials = Filter(name: "initials") { input, _ in
            guard case .string(let name) = input else {
                return input
            }
            return .string(String(name.split(separator: " ").compactMap(\.first)))
        }
        let environment = Environment(filters: [initials])
        #expect(environment.filters["initials"] != nil)
        #expect(try initials.function("Ada King Lovelace", FilterArguments()) == "AKL")
    }

    @Test func liquidValue() {
        let page: LiquidValue = ["title": "Installation", "tags": ["setup", "swift"], "word_count": 640]
        #expect(page.isTruthy)
        guard case .object(let object) = page else {
            Issue.record("expected an object")
            return
        }
        #expect(object.keys == ["title", "tags", "word_count"])
    }
}
