import Testing

@testable import Liquid

/// The locator analysis uses resolves every offset as the parser's resolver does, in any order.
@Suite("Source locator")
struct SourceLocatorTests {
    private static let source = (0..<600).map { index in
        ["a", "é", "\n", "{{ x }}", "日本", "\r\n", "🙂"][index % 7]
    }.joined()

    @Test func offsetsInAnyOrderMatchTheParsersLocations() {
        var locator = SourceLocator(source: Self.source, templateName: "t")
        var resolver = LocationResolver(source: Array(Self.source.utf8), templateName: "t")
        let size = Self.source.utf8.count
        let offsets = [0, 5, 1_000, 999, 3, size, size + 10, -4, 2_100, 257, 256, 255, 1_800, 0, 512]
        for offset in offsets {
            #expect(locator.location(at: offset) == resolver.location(at: offset), "\(offset)")
        }
        for offset in stride(from: size, through: 0, by: -37) {
            #expect(locator.location(at: offset) == resolver.location(at: offset), "\(offset)")
        }
        #expect(locator.byteCount == size)
    }

    @Test func anEmptySourceHasOneLocation() {
        var locator = SourceLocator(source: "", templateName: "")
        #expect(locator.location(at: 9) == TemplateLocation(templateName: "", line: 1, column: 1, offset: 0))
    }
}
