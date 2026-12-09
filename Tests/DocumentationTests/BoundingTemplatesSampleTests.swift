import Liquid
import Testing

/// The samples of the Bounding Templates article.
@Suite("Bounding templates samples")
struct BoundingTemplatesSampleTests {
    @Test func settingLimitsAndBreachingThem() throws {
        var limits = LiquidLimits.default
        limits.maxSourceBytes = 64 * 1024
        limits.maxParseDepth = 40

        let environment = Environment(limits: limits)
        let sameLimits = LiquidLimits(maxSourceBytes: 64 * 1024, maxParseDepth: 40)
        // limits == sameLimits
        #expect(limits == sameLimits)

        let menu =
            String(repeating: "{% for item in menu.items %}<li>{{ item.title }}", count: 50)
            + String(repeating: "</li>{% endfor %}", count: 50)

        do {
            _ = try environment.parse(menu, name: "menu")
            Issue.record("expected the depth limit")
        } catch let error as LiquidError where error.kind == .limitExceeded(.parseDepth) {
            print(error)
            #expect(
                "\(error)" == "Liquid limit (parseDepth) error (menu:1:1921): Nesting too deep: the limit is 40 levels")
            // Liquid limit (parseDepth) error (menu:1:1921): Nesting too deep: the limit is 40 levels
        }
    }

    @Test func limitErrorsAreNeverRecovered() {
        let environment = Environment(limits: LiquidLimits(maxParseDepth: 3), syntax: .lax)
        let error = #expect(throws: LiquidError.self) {
            try environment.parse(
                "{% if a %}{% if a %}{% if a %}{% if a %}{% endif %}{% endif %}{% endif %}{% endif %}")
        }
        #expect(error?.kind == .limitExceeded(.parseDepth))
    }

    @Test func depthAboveTheSafeMaximumIsClamped() {
        let environment = Environment(limits: LiquidLimits(maxParseDepth: 10_000))
        let deep = String(repeating: "{% if a %}", count: 129) + String(repeating: "{% endif %}", count: 129)
        let error = #expect(throws: LiquidError.self) { try environment.parse(deep) }
        #expect(error?.message == "Nesting too deep: the limit is 128 levels")
    }

    @Test func blocksAndExpressionsCountSeparately() throws {
        func source(lookupDepth: Int) -> String {
            let lookup = String(repeating: "a[", count: lookupDepth) + "b" + String(repeating: "]", count: lookupDepth)
            return String(repeating: "{% if a %}", count: 100) + "{{ \(lookup) }}"
                + String(repeating: "{% endif %}", count: 100)
        }
        #expect(throws: Never.self) { try Environment().parse(source(lookupDepth: 99)) }
        let error = #expect(throws: LiquidError.self) { try Environment().parse(source(lookupDepth: 101)) }
        #expect(error?.kind == .limitExceeded(.parseDepth))
    }

    @Test func oversizedSourceHasNoLocation() {
        let environment = Environment(limits: LiquidLimits(maxSourceBytes: 8))
        let error = #expect(throws: LiquidError.self) { try environment.parse("{{ page.title }}") }
        #expect(error?.kind == .limitExceeded(.sourceBytes))
        #expect(error?.location == nil)
    }
}
