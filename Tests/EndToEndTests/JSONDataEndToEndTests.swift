import Liquid
import LiquidTestSupport
import Testing

/// Data read from JSON with `LiquidValue(json:)` reaches templates in the document's order, through the public API
/// only.
@Suite("JSON data end to end")
struct JSONDataEndToEndTests {
    private static let json = #"""
        {
          "product": {"title": "Shirt", "price": 1999, "available": true, "tags": ["cotton", "blue"],
                      "dimensions": {"width": 50, "height": 70, "depth": 1.5}},
          "collection": {"zeta": 1, "alpha": 2, "mid": 3, "alpha": 4}
        }
        """#

    private func render(_ source: String) throws -> String {
        guard case .object(let data) = try LiquidValue(json: Self.json) else {
            Issue.record("expected an object")
            return ""
        }
        let globals = Dictionary(uniqueKeysWithValues: data.map { ($0.key, $0.value) })
        return try Environment(outputEscaping: .none).parse(source).render(globals)
    }

    @Test func loopsVisitPairsInDocumentOrder() throws {
        let output = try render("{% for pair in product %}{{ pair[0] }} {% endfor %}")
        #expect(output == "title price available tags dimensions ")
    }

    @Test func firstFollowsDocumentOrder() throws {
        let output = try render("{{ product | first | first }}={{ product | first | last }}/{{ collection | first }}")
        #expect(output == "title=Shirt/zeta1")
    }

    @Test func inspectedObjectsFollowDocumentOrder() throws {
        #expect(try render("{{ product.dimensions }}") == #"{"width"=>50, "height"=>70, "depth"=>1.5}"#)
        #expect(try render("{{ collection }}") == #"{"zeta"=>1, "alpha"=>4, "mid"=>3}"#)
    }

    @Test func aRepeatedKeyKeepsItsFirstPlaceAndLastValue() throws {
        let output = try render("{% for pair in collection %}{{ pair[0] }}={{ pair[1] }} {% endfor %}")
        #expect(output == "zeta=1 alpha=4 mid=3 ")
    }

    @Test func malformedDataFailsBeforeRendering() {
        let error = JSONHarness.error(#"{"product": {"title": "Shirt",}}"#)
        #expect(error?.kind == .syntax)
        #expect(error?.offset == 30)
    }
}
