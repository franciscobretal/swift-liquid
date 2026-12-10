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

    @Test func blocksAreRegisteredAsTags() throws {
        let environment = try ExtensionTesting.environment()
        #expect(environment.tags["repeat"] is RepeatBlock.Type)
        #expect(environment.tags["endrepeat"] == nil)
    }
}
