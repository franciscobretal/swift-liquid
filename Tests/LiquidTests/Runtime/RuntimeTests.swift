import Liquid
import Testing

private struct ShoutTag: LiquidTag {
    static let name = "shout"

    struct Node: LiquidNode {
        let text: String

        func render(into context: inout RenderContext) throws {
            try context.write(.string(text.uppercased()))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        Node(text: parser.markup)
    }
}

private protocol TagName {
    static var name: String { get }
}

private enum If: TagName { static let name = "if" }
private enum EndRaw: TagName { static let name = "endraw" }
private enum Hash: TagName { static let name = "#" }
private enum Empty: TagName { static let name = "" }
private enum Spaced: TagName { static let name = "two words" }

private struct NamedTag<Name: TagName>: LiquidTag {
    static var name: String { Name.name }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        ShoutTag.Node(text: parser.markup)
    }
}

private struct Pages: PartialSource {
    func partial(named name: String) throws -> PartialContent? {
        name == "header" ? .source("<h1>{{ title }}</h1>") : nil
    }
}

@Suite("Runtime")
struct RuntimeTests {
    @Test func limitsHaveSafeDefaults() {
        let limits = LiquidLimits.default
        #expect(limits.maxSourceBytes == 1_048_576)
        #expect(limits.maxParseDepth == 100)
        #expect(limits.maxPartialDepth == 32)
        #expect(limits.maxLoopIterations == 1_000_000)
        #expect(limits.maxRenderScore == 10_000_000)
        #expect(limits.maxOutputBytes == 8_388_608)
        #expect(limits.maxAssignBytes == 8_388_608)
        #expect(limits.maxRenderDuration == .seconds(5))
        #expect(LiquidLimits(maxRenderDuration: .seconds(1)).maxRenderDuration == .seconds(1))
        #expect(LimitKind.allCases.count == 8)
    }

    @Test func environmentDefaults() {
        let environment = Environment()
        #expect(environment.syntax == .strict)
        #expect(environment.undefined == .lenient)
        #expect(environment.outputEscaping == .html)
        #expect(environment.limits == .default)
        #expect(environment.tags.isEmpty)
        #expect(environment.partials == nil)
    }

    @Test func everyEnvironmentHasTheStandardFilters() throws {
        #expect(Environment().filters.count == 61)
        #expect(Environment().filters["upcase"]?.isUndefined == false)
        let loud = Filter(name: "upcase") { _, _ in "replaced" }
        let replaced = Environment(filters: [loud])
        #expect(replaced.filters.count == 61)
        #expect(try replaced.filters["upcase"]?.function("x", FilterArguments(), FilterContext()) == "replaced")
    }

    @Test func hostFiltersAndTagsAreRegistered() throws {
        let first = Filter(name: "shout") { input, _ in input }
        let second = Filter(name: "shout") { _, _ in "replaced" }
        let environment = try Environment(
            undefined: .strict, outputEscaping: .none, filters: [first, second], tags: [ShoutTag.self],
            partials: Pages())
        #expect(environment.filters.count == Environment().filters.count + 1)
        #expect(try environment.filters["shout"]?.function("x", FilterArguments(), FilterContext()) == "replaced")
        #expect(environment.filters["shout"]?.isUndefined == false)
        #expect(environment.tags["shout"] != nil)
        #expect(try environment.partials?.partial(named: "header") != nil)
        #expect(try environment.partials?.partial(named: "footer") == nil)
    }

    @Test(
        arguments: [
            ([NamedTag<If>.self], "The custom tag 'if' has the name of a standard tag"),
            ([NamedTag<EndRaw>.self], "The custom tag 'endraw' has the name of a standard tag"),
            ([NamedTag<Hash>.self], "The custom tag name '#' is not a word of letters, digits and underscores"),
            ([NamedTag<Empty>.self], "The custom tag name '' is not a word of letters, digits and underscores"),
            (
                [NamedTag<Spaced>.self],
                "The custom tag name 'two words' is not a word of letters, digits and underscores"
            ),
            ([ShoutTag.self, ShoutTag.self], "Two custom tags are named 'shout'"),
        ] as [([any LiquidTag.Type], String)])
    func customTagsThatCouldNeverBeReachedAreRejected(tags: [any LiquidTag.Type], message: String) {
        #expect {
            try Environment(tags: tags)
        } throws: { error in
            let error = error as? LiquidError
            return error?.kind == .argument && error?.message == message && error?.location == nil
        }
    }

    @Test func filterArgumentsDefaultToEmpty() {
        let arguments = FilterArguments()
        #expect(arguments.positional.isEmpty)
        #expect(arguments.keyword.isEmpty)
        let given = FilterArguments(positional: [1], keyword: ["k": 2])
        #expect(given.positional == [1])
        #expect(given.keyword["k"] == 2)
    }

    @Test func errorsDescribeThemselves() {
        let location = TemplateLocation(templateName: "page", line: 2, column: 5, offset: 9)
        let error = LiquidError(kind: .syntax, message: "bad", location: location)
        #expect(error.description == "Liquid syntax error (page:2:5): bad")
        let limit = LiquidError(kind: .limitExceeded(.outputBytes), message: "big", location: nil)
        #expect(limit.description == "Liquid limit (outputBytes) error: big")
        #expect(TemplateLocation(templateName: "", line: 1, column: 2, offset: 1).description == "1:2")
        let kinds: [LiquidError.Kind] = [.render, .undefinedVariable, .undefinedFilter, .argument]
        #expect(kinds.map(\.description) == ["render", "undefined variable", "undefined filter", "argument"])
    }

    @Test func parsedPartialsAreTemplates() throws {
        let template = try Environment().parse("x", name: "partial")
        guard case .template(let parsed) = PartialContent.template(template) else {
            Issue.record("expected a template")
            return
        }
        #expect(parsed.name == "partial")
        #expect(parsed.warnings.isEmpty)
    }
}
