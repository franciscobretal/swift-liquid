import Liquid

/// The tag whose loop over its markup the Extending article shows.
struct LabelsTag: LiquidTag {
    static let name = "labels"

    struct Node: LiquidNode {
        let labels: [LiquidExpression]

        func render(into context: inout RenderContext) throws {
            for (index, label) in labels.enumerated() {
                try context.write(.string(index == 0 ? "" : " "))
                try context.write(try context.evaluate(label))
            }
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        // {% labels 'sale', 'new', product.type %}
        var labels = [try parser.parseExpression()]
        while !parser.isAtEnd {
            guard parser.consume(",") else {
                throw parser.syntaxError("Expected ',' between labels")
            }
            labels.append(try parser.parseExpression())
        }
        return Node(labels: labels)
    }
}
