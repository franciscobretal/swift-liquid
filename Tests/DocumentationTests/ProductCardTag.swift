import Liquid

/// The tag of the Extending article that renders a partial, whose rendering and analysis the `RenderContext` and
/// `NodeAnalysis` documentation show.
struct ProductCardTag: LiquidTag {
    static let name = "product_card"

    struct Node: LiquidNode {
        let product: LiquidExpression

        func render(into context: inout RenderContext) throws {
            let product = try context.evaluate(self.product)
            try context.renderPartial(named: "product-card", with: ["product": product, "size": .int(2)])
        }

        func analyze(into analysis: inout NodeAnalysis) {
            analysis.renderPartial(named: "product-card", arguments: [("product", product)], variables: ["size"])
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        let product = try parser.parseExpression()
        try parser.expectEnd()
        return Node(product: product)
    }
}
