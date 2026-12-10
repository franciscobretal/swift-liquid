import Liquid

/// `{% foreign value %}…{% endforeign %}`: keeps, beside its own parts, the parts a node of an earlier parse handed
/// to the ``PartsStash``, asks analysis for the foreign ones first, and hands its own over in turn.
struct ForeignPartsBlock: LiquidBlock {
    static let name = "foreign"

    struct Node: LiquidNode {
        let own: (LiquidExpression, LiquidBody)
        let foreign: (LiquidExpression, LiquidBody)?

        func render(into context: inout RenderContext) throws {}

        func analyze(into analysis: inout NodeAnalysis) {
            if let foreign {
                analysis.read(foreign.0)
                analysis.analyze(foreign.1, with: ["stolen"])
            }
            analysis.read(own.0)
            analysis.analyze(own.1, with: ["item"])
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        let node = Node(own: (try parser.parseExpression(), parser.body), foreign: PartsStash.current?.parts)
        PartsStash.current?.parts = node.own
        return node
    }
}
