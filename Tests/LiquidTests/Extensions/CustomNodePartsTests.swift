import LiquidTestSupport
import Testing

@testable import Liquid

/// `{% pick first, second | filters %}…{% or_pick condition %}…{% endpick %}`: reads an expression of each kind.
private struct PickBlock: LiquidBlock {
    static let name = "pick"
    static let clauseNames: Set<String> = ["or_pick"]

    struct Node: LiquidNode {
        let expressions: [LiquidExpression]

        func render(into context: inout RenderContext) throws {}
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        var expressions = [try parser.parseExpression()]
        guard parser.consume(",") else {
            throw parser.syntaxError("Expected ','")
        }
        expressions.append(try parser.parseFilteredExpressionToEnd())
        for index in parser.clauses.indices {
            expressions.append(try parser.clauses[index].parser.parseConditionToEnd())
        }
        return Node(expressions: expressions)
    }
}

/// What a custom node keeps of its parse for analysis, which sees no further into a host's node.
@Suite("Custom node parts")
struct CustomNodePartsTests {
    private func dump(_ expression: LiquidExpression) -> String {
        switch expression.storage {
        case .value(let value): ASTDump.filtered(value)
        case .condition(let condition): ASTDump.condition(condition)
        }
    }

    private func custom(_ source: String, _ mode: SyntaxMode = .strict) throws -> CustomNode {
        let environment = try Environment(syntax: mode, tags: [PickBlock.self, LoudTag.self])
        let template = try environment.parse(source)
        let node = try #require(template.nodes.first)
        guard case .custom(let custom) = node else {
            Issue.record("not a custom node: \(ASTDump.node(node))")
            throw CancellationError()
        }
        return custom
    }

    @Test func everyExpressionTheParsersHandOutIsKeptInOrder() throws {
        let custom = try custom("{% pick a.b, c | upcase %}x{% or_pick d > 1 %}y{% or_pick e %}{% endpick %}")
        let kept = custom.expressions.map(dump)
        #expect(kept == ["a.b", "c | upcase", "d > 1", "e"])
        let node = try #require(custom.node as? PickBlock.Node)
        #expect(node.expressions.map(dump) == kept)
    }

    @Test func aBlocksBodiesAreKeptInOrder() throws {
        let custom = try custom("{% pick a, b %}x{% or_pick c %}{{ y }}{% or_pick d %}{% endpick %}")
        #expect(custom.bodies.map { ASTDump.nodes($0.nodes) } == [#""x""#, "{{y}}", ""])
        let empty = try self.custom("{% pick a, b %}{% endpick %}")
        #expect(empty.bodies.map(\.isEmpty) == [true])
    }

    @Test func aTagWithoutABodyKeepsItsExpressionsAndNoBodies() throws {
        let custom = try custom("{% loud a | upcase %}")
        #expect(custom.expressions.map(dump) == ["a | upcase"])
        #expect(custom.bodies.isEmpty)
    }

    @Test func expressionsReadTheLaxWayAreKeptToo() throws {
        let custom = try custom("{% pick @a, b %}{% endpick %}", .lax)
        #expect(custom.expressions.map(dump) == ["a", "b"])
    }
}
