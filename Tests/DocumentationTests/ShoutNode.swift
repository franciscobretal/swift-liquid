import Liquid

struct ShoutNode: LiquidNode {
    let value: LiquidExpression

    func render(into context: inout RenderContext) throws {
        guard case .string(let text) = try context.evaluate(value) else {
            return
        }
        try context.write(.string(text.uppercased()))
    }
}
