import Liquid

struct CountdownNode: LiquidNode {
    let start: LiquidExpression
    let body: LiquidBody

    func render(into context: inout RenderContext) throws {
        guard case .int(let start) = try context.evaluate(start), start > 0 else {
            return
        }
        for remaining in (1...start).reversed() {
            guard try context.renderIteration(body, with: ["remaining": .int(remaining)]) else { break }
        }
    }

    func analyze(into analysis: inout NodeAnalysis) {
        analysis.read(start)
        analysis.analyze(body, with: ["remaining"])
    }
}

/// `{% countdown n %}…{% endcountdown %}`, the tag of the `NodeAnalysis` sample's node.
struct CountdownBlock: LiquidBlock {
    static let name = "countdown"

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        let start = try parser.parseExpression()
        try parser.expectEnd()
        return CountdownNode(start: start, body: parser.body)
    }
}
