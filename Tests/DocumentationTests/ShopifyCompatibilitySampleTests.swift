import Liquid
import Testing

/// The samples of the Shopify Compatibility article.
@Suite("Shopify compatibility samples")
struct ShopifyCompatibilitySampleTests {
    @Test func shopifyDefaults() {
        let shopify = Environment(syntax: .lax, outputEscaping: .none)
        #expect(shopify.syntax == .lax)
        #expect(shopify.outputEscaping == .none)
        #expect(shopify.undefined == .lenient)
    }
}
