import Liquid
import LiquidTestSupport
import Testing

private struct EndRepeatTag: LiquidTag {
    static let name = "endrepeat"

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        try LoudTag.parse(&parser)
    }
}

private struct ClauseBlock<Clause: ClauseName>: LiquidBlock {
    static var name: String { "clausy" }
    static var clauseNames: Set<String> { [Clause.name] }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        try LoudTag.parse(&parser)
    }
}

private protocol ClauseName {
    static var name: String { get }
}

private enum Else: ClauseName { static let name = "else" }
private enum When: ClauseName { static let name = "when" }
private enum If: ClauseName { static let name = "if" }
private enum EndIf: ClauseName { static let name = "endif" }
private enum Loud: ClauseName { static let name = "loud" }
private enum EndRepeat: ClauseName { static let name = "endrepeat" }
private enum Spaced: ClauseName { static let name = "or else" }

@Suite("Custom tag names")
struct CustomTagNameTests {
    @Test(
        arguments: [
            ([RepeatBlock.self, EndRepeatTag.self], "Two custom tags are named 'endrepeat'"),
            ([EndRepeatTag.self, RepeatBlock.self], "Two custom tags are named 'endrepeat'"),
            ([ClauseBlock<If>.self], "The clause 'if' of 'clausy' has the name of a standard tag"),
            ([ClauseBlock<EndIf>.self], "The clause 'endif' of 'clausy' has the name of a standard tag"),
            ([LoudTag.self, ClauseBlock<Loud>.self], "The clause 'loud' of 'clausy' has the name of a custom tag"),
            (
                [RepeatBlock.self, ClauseBlock<EndRepeat>.self],
                "The clause 'endrepeat' of 'clausy' has the name of a custom tag"
            ),
            (
                [ClauseBlock<Spaced>.self],
                "The clause name 'or else' is not a word of letters, digits and underscores"
            ),
        ] as [([any LiquidTag.Type], String)])
    func namesThatCouldNeverBeReachedAreRejected(tags: [any LiquidTag.Type], message: String) {
        let error = thrownLiquidError { try Environment(tags: tags) }
        #expect(error?.kind == .argument)
        #expect(error?.message == message)
    }

    @Test func standardClausesMayBeReused() throws {
        let environment = try Environment(tags: [ClauseBlock<Else>.self, RepeatBlock.self])
        #expect(try environment.parse("{% clausy 'a' %}{% else %}{% endclausy %}").render() == "A")
        #expect(throws: Never.self) { try Environment(tags: [ClauseBlock<When>.self]) }
    }

    @Test func oneTypeServesEveryNameItIsGiven() throws {
        let environment = try Environment(
            outputEscaping: .none, tags: ["name_of": NameTag.self, "which": NameTag.self, "loud": LoudTag.self])
        #expect(try environment.parse("{% name_of %} {% which %} {% loud 'a' %}").render() == "name_of:nil which:nil A")
        #expect(environment.tags.keys.sorted() == ["loud", "name_of", "which"])
        #expect(environment.tags["which"] is NameTag.Type)
    }

    @Test func aTypeRegisteredByNameIsNotReachedByItsOwnName() throws {
        let environment = try Environment(tags: ["which": NameTag.self])
        let error = thrownLiquidError { try environment.parse("{% name_of %}") }
        #expect(error?.message == "Unknown tag 'name_of'")
    }

    @Test func eachNameOfABlockHasItsOwnEndTagAndClauses() throws {
        let environment = try Environment(tags: ["repeat": RepeatBlock.self, "times": RepeatBlock.self])
        #expect(try environment.parse("{% times 2 %}{{ index }}{% endtimes %}").render() == "12")
        #expect(try environment.parse("{% times 0 %}x{% else %}none{% endtimes %}").render() == "none")
        #expect(try environment.parse("{% repeat 1 %}{% times 2 %}x{% endtimes %}{% endrepeat %}").render() == "xx")
        let crossed = thrownLiquidError { try environment.parse("{% times 2 %}x{% endrepeat %}") }
        #expect(crossed?.message == "'endrepeat' is not a valid delimiter for times tags. use endtimes")
        let unclosed = thrownLiquidError { try environment.parse("{% times 2 %}x") }
        #expect(unclosed?.message == "'times' tag was never closed")
    }

    /// Names are matched exactly, as Ruby matches them: another case is another tag, and an end tag closes only the
    /// block opened with its own name.
    @Test(
        arguments: [
            ("{% A 1 %}x{% endA %}", "Unknown tag 'A'"),
            ("{% a 1 %}x{% endA %}", "'endA' is not a valid delimiter for a tags. use enda"),
            ("{% a 1 %}x{% endb %}", "'endb' is not a valid delimiter for a tags. use enda"),
            ("{% endb %}", "Unknown tag 'endb'"),
            ("x{% enda %}y", "Unknown tag 'enda'"),
            ("{% X %}x{% endX %}", "Unknown tag 'X'"),
            ("{% x %}x{% endX %}", "'x' tag was never closed"),
            ("{% x %}x{% endy %}", "'x' tag was never closed"),
            ("{% endy %}", "Unknown tag 'endy'"),
        ])
    func strayAndWrongCaseTagsOfSeveralNamesFail(source: String, message: String) throws {
        let environment = try Environment(
            tags: ["a": RepeatBlock.self, "b": RepeatBlock.self, "x": HighlightBlock.self, "y": HighlightBlock.self])
        let error = thrownLiquidError { try environment.parse(source) }
        #expect(error?.kind == .syntax)
        #expect(error?.message == message)
    }

    @Test(
        arguments: [
            (["if": LoudTag.self], "The custom tag 'if' has the name of a standard tag"),
            (["endraw": LoudTag.self], "The custom tag 'endraw' has the name of a standard tag"),
            (["raw": RepeatBlock.self], "The custom tag 'raw' has the name of a standard tag"),
            (
                ["two words": LoudTag.self],
                "The custom tag name 'two words' is not a word of letters, digits and underscores"
            ),
            (["": LoudTag.self], "The custom tag name '' is not a word of letters, digits and underscores"),
            (["times": RepeatBlock.self, "endtimes": LoudTag.self], "Two custom tags are named 'endtimes'"),
            (["a": RepeatBlock.self, "enda": RepeatBlock.self], "Two custom tags are named 'enda'"),
            (
                ["cap": ClauseBlock<Loud>.self, "loud": LoudTag.self],
                "The clause 'loud' of 'cap' has the name of a custom tag"
            ),
            (["cap": ClauseBlock<If>.self], "The clause 'if' of 'cap' has the name of a standard tag"),
            (
                ["cap": ClauseBlock<EndRepeat>.self, "repeat": RepeatBlock.self],
                "The clause 'endrepeat' of 'cap' has the name of a custom tag"
            ),
        ] as [([String: any LiquidTag.Type], String)])
    func everyNameGivenFollowsTheRules(tags: [String: any LiquidTag.Type], message: String) {
        let error = thrownLiquidError { try Environment(tags: tags) }
        #expect(error?.kind == .argument)
        #expect(error?.message == message)
    }

    @Test func clashesAreReportedTheSameWhateverTheDictionaryOrder() {
        // `endb` clashes with the end tag of `b`, and `enda` with that of `a`: the names are checked in order.
        for _ in 0..<20 {
            var tags: [String: any LiquidTag.Type] = [:]
            for name in ["b", "endb", "a", "enda"].shuffled() {
                tags[name] = name.hasPrefix("end") ? LoudTag.self : RepeatBlock.self
            }
            #expect(thrownLiquidError { try Environment(tags: tags) }?.message == "Two custom tags are named 'enda'")
        }
    }

    @Test func emptyDictionaryRegistersNothing() throws {
        #expect(try Environment(tags: [:] as [String: any LiquidTag.Type]).tags.isEmpty)
    }

    @Test func blocksAreRegisteredAsTags() throws {
        let environment = try ExtensionTesting.environment()
        #expect(environment.tags["repeat"] is RepeatBlock.Type)
        #expect(environment.tags["endrepeat"] == nil)
    }
}
