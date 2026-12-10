import Liquid
import LiquidTestSupport
import Testing

/// `{% fz_probe … %}`: reads its markup with every cursor method of `TagParser` until it ends, and writes what it read.
private struct ProbeTag: LiquidTag {
    static let name = "fz_probe"

    struct Node: LiquidNode {
        let values: [LiquidExpression]

        func render(into context: inout RenderContext) throws {
            for value in values {
                try context.write(try context.evaluate(value))
            }
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        var values: [LiquidExpression] = []
        while !parser.isAtEnd {
            if let argument = try parser.parseKeywordArgument() {
                values.append(argument.value)
            } else if parser.consume(",") || parser.consume("by") || parser.parseWord() != nil {
                continue
            } else {
                values.append(try parser.parseExpression())
            }
        }
        try parser.expectEnd()
        return Node(values: values)
    }
}

/// `{% fz_echo value | filters %}` and `{% fz_if condition %}`: the methods that read the rest of the markup.
private struct RestTag: LiquidTag {
    static let name = "fz_echo"

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        ProbeTag.Node(values: [try parser.parseFilteredExpressionToEnd()])
    }
}

/// `{% fz_each n %}…{% fz_else %}…{% endfz_each %}`: a loop block over a count from the template.
private struct EachBlock: LiquidBlock {
    static let name = "fz_each"
    static let clauseNames: Set<String> = ["fz_else", "else"]

    struct Node: LiquidNode {
        let count: LiquidExpression
        let condition: LiquidExpression?
        let bodies: [LiquidBody]

        func render(into context: inout RenderContext) throws {
            let count = try context.evaluate(count)
            guard case .int(let times) = count, times > 0 else {
                for body in bodies.dropFirst() {
                    try context.render(body)
                }
                return
            }
            for index in 0..<times {
                try context.countIteration()
                if let condition, try context.evaluate(condition) == false {
                    continue
                }
                let text = try context.capture(bodies[0], with: ["i": .int(index)])
                try context.write(text)
                try context.assign(text, to: "last")
                if context.interrupt == .break {
                    return
                }
                context.interrupt = nil
            }
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        let count = try parser.parseExpression()
        let condition = parser.consume("if") ? try parser.parseConditionToEnd() : nil
        try parser.expectEnd()
        return Node(count: count, condition: condition, bodies: [parser.body] + parser.clauses.map(\.body))
    }
}

/// Random templates that use custom tags and blocks never crash, fail only with a `LiquidError`, parse and render
/// the same way every time, and stay within the output limit.
@Suite("Extension fuzzing")
struct ExtensionFuzzTests {
    private static let limits = LiquidLimits(
        maxLoopIterations: 2_000, maxRenderScore: 20_000, maxOutputBytes: 4_096, maxAssignBytes: 1_024)

    private static let pieces =
        RandomTemplates.pieces + [
            "{% fz_probe ", "{% fz_echo ", "{% fz_each ", "{% fz_else %}", "{% endfz_each %}", "fz_probe", "fz_each",
            "endfz_each", " if ", " by ", "a: ", "{% fz_each 3 %}{{ i }}{% fz_probe i, k: 'x' by 2 %}{% endfz_each %}",
            "{% fz_each 9999 %}xxxxxxxxxx{% endfz_each %}", "{% fz_each 2 if i > 0 %}{% break %}{% endfz_each %}",
        ]

    private func environment(_ mode: SyntaxMode) throws -> Environment {
        try Environment(
            limits: Self.limits, syntax: mode, outputEscaping: .html,
            tags: [ProbeTag.self, RestTag.self, EachBlock.self])
    }

    private func outcome(_ source: String, _ mode: SyntaxMode) -> String {
        do {
            let template = try environment(mode).parse(source)
            #expect(template.analyze() == template.analyze(), "analysis is deterministic: \(source)")
            let output = try template.render(["a": [1, 2], "b": ["c": "<x>"], "i": 1])
            #expect(output.utf8.count <= Self.limits.maxOutputBytes)
            return "ok " + output
        } catch let error as LiquidError {
            return "error \(error.kind) \(error.message) \(String(describing: error.location))"
        } catch {
            Issue.record("a non-Liquid error escaped: \(error)")
            return "foreign"
        }
    }

    private func checkProperties(_ source: String) {
        let strict = outcome(source, .strict)
        #expect(outcome(source, .strict) == strict, "parsing and rendering are deterministic: \(source)")
        #expect(outcome(source, .warn) == outcome(source, .lax), "warn mode reads as lax mode does: \(source)")
    }

    @Test(arguments: 0..<4)
    func randomTemplatesWithCustomTags(batch: UInt64) {
        var generator = SplitMix64(seed: 0xC057 + batch)
        for _ in 0..<500 {
            let length = 1 + Int(generator.next() % 30)
            let source = (0..<length).map { _ in Self.pieces[Int(generator.next() % UInt64(Self.pieces.count))] }
            checkProperties(source.joined())
        }
    }

    @Test func mutatedCustomTags() {
        let seeds = [
            "{% fz_each n if a.size > 1 %}{% fz_probe a[i], key: b.c by 'x' %}{% fz_else %}none{% endfz_each %}",
            "{% fz_echo b.c | upcase | append: 'x' %}{% liquid\nfz_each 2\nfz_probe i\nendfz_each\n%}",
        ]
        var generator = SplitMix64(seed: 0xE47E)
        for _ in 0..<1_000 {
            checkProperties(RandomTemplates.mutate(seeds[Int(generator.next() % UInt64(seeds.count))], &generator))
        }
    }
}
