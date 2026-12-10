import Liquid
import LiquidTestSupport
import Testing

/// `{% let name = value %}…{% endlet %}`: renders its body with `name` set, and says so to analysis.
private struct LetBlock: LiquidBlock {
    static let name = "let"

    struct Node: LiquidNode {
        let name: String
        let value: LiquidExpression
        let body: LiquidBody

        func render(into context: inout RenderContext) throws {
            try context.render(body, with: [name: try context.evaluate(value)])
        }

        func analyze(into analysis: inout NodeAnalysis) {
            analysis.read(value)
            analysis.analyze(body, with: [name])
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        guard let name = parser.parseWord(), parser.consume("=") else {
            throw parser.syntaxError("Expected 'let name = value'")
        }
        return Node(name: name, value: try parser.parseFilteredExpressionToEnd(), body: parser.body)
    }
}

/// `{% store name = value %}`: assigns, and says so to analysis.
private struct StoreTag: LiquidTag {
    static let name = "store"

    struct Node: LiquidNode {
        let name: String
        let value: LiquidExpression

        func render(into context: inout RenderContext) throws {
            try context.assign(try context.evaluate(value), to: name)
        }

        func analyze(into analysis: inout NodeAnalysis) {
            analysis.analyzeRecordedParts()
            analysis.assign(name)
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        guard let name = parser.parseWord(), parser.consume("=") else {
            throw parser.syntaxError("Expected 'store name = value'")
        }
        return Node(name: name, value: try parser.parseFilteredExpressionToEnd())
    }
}

/// `{% silent a, b %}…{% or %}…{% endsilent %}`: tells analysis nothing, to show that nothing escapes it.
private struct SilentBlock: LiquidBlock {
    static let name = "silent"
    static let clauseNames: Set<String> = ["or"]

    struct Node: LiquidNode {
        func render(into context: inout RenderContext) throws {}

        func analyze(into analysis: inout NodeAnalysis) {}
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        _ = try parser.parseExpression()
        _ = parser.consume(",")
        _ = try parser.parseFilteredExpressionToEnd()
        for index in parser.clauses.indices {
            _ = try parser.clauses[index].parser.parseConditionToEnd()
        }
        return Node()
    }
}

/// `{% greedy value %}…{% endgreedy %}`: asks for its parts many times over, which analysis takes once.
private struct GreedyBlock: LiquidBlock {
    static let name = "greedy"

    struct Node: LiquidNode {
        let value: LiquidExpression
        let body: LiquidBody

        func render(into context: inout RenderContext) throws {}

        func analyze(into analysis: inout NodeAnalysis) {
            for _ in 0..<1_000 {
                analysis.read(value)
                analysis.analyze(body, with: ["item"])
                analysis.analyzeRecordedParts()
            }
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        Node(value: try parser.parseExpression(), body: parser.body)
    }
}

/// Custom tags and blocks take part in analysis with no work from the host, and can add what only they know.
@Suite("Custom node analysis")
struct CustomNodeAnalysisTests {
    private func analyze(_ source: String, following partials: [String: String]? = nil) throws -> TemplateAnalysis {
        let environment = try AnalysisTesting.environment(
            partials: partials ?? [:],
            tags: ExtensionTesting.tags + [LetBlock.self, StoreTag.self, SilentBlock.self, GreedyBlock.self])
        return try environment.parse(source, name: "test").analyze(followingPartials: partials != nil)
    }

    @Test func aCustomTagReadsWhatItsParserReturnedByDefault() throws {
        let analysis = try analyze("{% loud product.title | append: suffix %}")
        #expect(analysis.globals.map(\.lookup.description) == ["product.title", "suffix"])
        #expect(analysis.filters.map(\.name) == ["append"])
        #expect(analysis.tags.map(\.name) == ["loud"])
        #expect(analysis.tags.first?.location.offset == 0)
    }

    @Test func aCustomBlockAnalysesEveryBodyByDefault() throws {
        let source = "{% repeat times %}{{ index }}{% render 'p' %}{% else %}{{ none | upcase }}{% endrepeat %}"
        let analysis = try analyze(source)
        #expect(analysis.globals.map(\.lookup.description) == ["times", "index", "none"])
        #expect(analysis.tags.map(\.name) == ["repeat", "render"])
        #expect(analysis.partials.map(\.name) == ["p"])
        #expect(analysis.filters.map(\.name) == ["upcase"])
    }

    @Test func clauseExpressionsAreReadAtTheTag() throws {
        let analysis = try analyze("{% only_if a > b %}{% otherwise %}{{ c }}{% endonly_if %}")
        #expect(analysis.globals.map(\.lookup.description) == ["a", "b", "c"])
        #expect(analysis.globals.map(\.location.offset) == [0, 0, 34])
    }

    @Test func aNodeCanDeclareTheVariablesOfItsBody() throws {
        let analysis = try analyze("{% let shown = product.title %}{{ shown }}{% endlet %}{{ shown }}")
        #expect(analysis.globals.map(\.lookup.description) == ["product.title", "shown"])
        #expect(analysis.locals.map(\.lookup.description) == ["shown"])
        #expect(analysis.locals.first?.location.offset == 31)
    }

    @Test func aNodeCanAssign() throws {
        let analysis = try analyze("{{ total }}{% store total = price | times: 2 %}{{ total }}")
        #expect(analysis.globals.map(\.lookup.description) == ["total", "price"])
        #expect(analysis.locals.map(\.lookup.description) == ["total"])
        #expect(analysis.filters.map(\.name) == ["times"])
    }

    @Test func whatANodeLeavesOutIsStillAnalysed() throws {
        let analysis = try analyze("{% silent a, b | upcase %}{{ c }}{% or d %}{{ e }}{% endsilent %}")
        #expect(analysis.globals.map(\.lookup.description) == ["a", "b", "d", "c", "e"])
        #expect(analysis.filters.map(\.name) == ["upcase"])
    }

    @Test func customNodesInsideFollowedPartialsAreAnalysed() throws {
        let analysis = try analyze(
            "{% render 'p', v: 1 %}", following: ["p": "{% let w = v %}{{ w }}{{ x }}{% endlet %}"])
        #expect(analysis.locals.map(\.lookup.description) == ["v", "w"])
        #expect(analysis.globals.map(\.lookup.description) == ["x"])
    }

    @Test func customNodesNestInsideOneAnother() throws {
        let analysis = try analyze(
            "{% let a = 1 %}{% repeat 2 %}{% let b = a %}{{ a }}{{ b }}{% endlet %}{% endrepeat %}{% endlet %}")
        #expect(analysis.globals.isEmpty)
        #expect(analysis.locals.map(\.lookup.description) == ["a", "a", "b"])
    }

    @Test func repeatedRequestsForThePartsAreTakenOnce() throws {
        let analysis = try analyze("{% greedy list %}{{ item }}{% for i in x %}{% endfor %}{% endgreedy %}")
        #expect(analysis.globals.map(\.lookup.description) == ["list", "x"])
        #expect(analysis.locals.map(\.lookup.description) == ["item"])
        #expect(analysis.tags.map(\.name) == ["greedy", "for"])
    }

    @Test func whatABlockBodyAssignsIsOnlyPossiblyAssignedAfterIt() throws {
        let analysis = try analyze(
            "{% let a = 1 %}{% assign secret = 1 %}{{ secret }}{% endlet %}{{ secret }}{% store kept = 1 %}{{ kept }}")
        #expect(analysis.locals.map(\.lookup.description) == ["secret", "kept"])
        #expect(analysis.globals.map(\.lookup.description) == ["secret"])
    }

    @Test func clauseExpressionsAreLocatedAtTheirClause() throws {
        let analysis = try analyze(
            "{% only_if a %}\n{% otherwise %}{% endonly_if %}{% silent b, c %}{% or d %}{% endsilent %}")
        #expect(
            analysis.globals.map { "\($0.lookup)@\($0.location.line):\($0.location.column)" } == [
                "a@1:1", "b@2:32", "c@2:32", "d@2:49",
            ])
    }

    /// A node that keeps parts of a node at the same offset in another template, or another parse of the same
    /// source, has them ignored: the parts are told apart by the parse that made them, not by their tag's offset.
    @Test(arguments: ["{% keep secret %}{{ hidden }}{% endkeep %}", nil])
    func partsOfANodeInAnotherParseAreIgnored(donor: String?) throws {
        let environment = try AnalysisTesting.environment(tags: [KeepBlock.self, ForeignPartsBlock.self])
        let source = "{% foreign list %}{{ item }}{{ other }}{% endforeign %}"
        let analysis = try PartsStash.$current.withValue(PartsStash()) {
            _ = try environment.parse(donor ?? source)
            return try environment.parse(source).analyze()
        }
        #expect(analysis.globals.map(\.lookup.description) == ["list", "other"])
        #expect(analysis.locals.map(\.lookup.description) == ["item"])
    }
}
