import Testing

@testable import Liquid

@Suite("Locations")
struct LocationResolverTests {
    private func resolver(_ source: String) -> LocationResolver {
        LocationResolver(source: Array(source.utf8), templateName: "page")
    }

    @Test func linesAndColumnsInAnyOrder() {
        var locations = resolver("ab\nçd\n\nx")
        let offsets = [0, 1, 2, 3, 5, 6, 7, 8, 9, 5, 0, 8]
        let resolved = offsets.map { locations.location(at: $0) }
        #expect(resolved.map(\.line) == [1, 1, 1, 2, 2, 2, 3, 4, 4, 2, 1, 4])
        #expect(resolved.map(\.column) == [1, 2, 3, 1, 2, 3, 1, 1, 2, 2, 1, 1])
        #expect(resolved.map(\.offset) == offsets)
        #expect(resolved.allSatisfy { $0.templateName == "page" })
    }

    @Test func offsetsOutsideTheSourceAreClamped() {
        var locations = resolver("ab")
        #expect(locations.location(at: -4).offset == 0)
        #expect(locations.location(at: 99) == TemplateLocation(templateName: "page", line: 1, column: 3, offset: 2))
    }

    @Test func emptySource() {
        var locations = resolver("")
        #expect(locations.location(at: 0) == TemplateLocation(templateName: "page", line: 1, column: 1, offset: 0))
    }
}
