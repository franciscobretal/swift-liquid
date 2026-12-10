import Liquid
import LiquidTestSupport
import Testing

/// A tag that records what its parser reads, as text, for the tests to compare.
private struct ProbeTag: LiquidTag {
    static let name = "probe"

    struct Node: LiquidNode {
        let values: [LiquidExpression]

        func render(into context: inout RenderContext) throws {
            for value in values {
                try context.write("[")
                try context.write(try context.evaluate(value))
                try context.write("]")
            }
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        var values: [LiquidExpression] = []
        while !parser.isAtEnd {
            if let argument = try parser.parseKeywordArgument() {
                values.append(argument.value)
            } else if parser.consume(",") || parser.consume("and") {
                continue
            } else {
                values.append(try parser.parseExpression())
            }
        }
        return Node(values: values)
    }
}

/// A tag that throws the errors a host might.
private struct ComplainingTag: LiquidTag {
    static let name = "complain"

    struct Unreadable: Error, CustomStringConvertible {
        var description: String { "unreadable markup" }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        switch parser.parseWord() {
        case "unlocated": throw LiquidError(kind: .argument, message: "no location", location: nil)
        case "foreign": throw Unreadable()
        case "elsewhere":
            let location = TemplateLocation(templateName: "other", line: 9, column: 9, offset: 99)
            throw LiquidError(kind: .syntax, message: "elsewhere", location: location)
        default: throw parser.syntaxError("complaint")
        }
    }
}

/// A tag that reports what it was given.
private struct EchoMarkupTag: LiquidTag {
    static let name = "echo_markup"

    struct Node: LiquidNode {
        let text: String

        func render(into context: inout RenderContext) throws {
            try context.write(.string(text))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        let location = parser.location
        let summary = [
            parser.name, "<\(parser.markup)>", "\(location.line):\(location.column)",
            "\(parser.environment.syntax)", "\(parser.body.isEmpty)", "\(parser.clauses.count)",
        ]
        return Node(text: summary.joined(separator: " "))
    }
}

/// `{% caution word %}`: accepts any word, and warns about `maybe`.
private struct CautionTag: LiquidTag {
    static let name = "caution"

    struct Node: LiquidNode {
        func render(into context: inout RenderContext) throws {}
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        if parser.consume("maybe") {
            parser.warn("'maybe' is probably a mistake")
        }
        try parser.expectEnd()
        return Node()
    }
}

/// `{% stuck … %}`: a careless loop that reads only commas, and so reads nothing of other markup.
private struct StuckTag: LiquidTag {
    static let name = "stuck"

    struct Node: LiquidNode {
        let commas: Int

        func render(into context: inout RenderContext) throws {
            try context.write(.int(commas))
        }
    }

    static func parse(_ parser: inout TagParser) throws -> any LiquidNode {
        var commas = 0
        while !parser.isAtEnd {
            if parser.consume(",") {
                commas += 1
            }
        }
        try parser.expectEnd()
        return Node(commas: commas)
    }
}

@Suite("Tag parser")
struct TagParserTests {
    private func environment(_ mode: SyntaxMode = .strict, limits: LiquidLimits = .untimed) throws -> Environment {
        try Environment(
            limits: limits, syntax: mode, outputEscaping: .none,
            tags: [
                ProbeTag.self, ComplainingTag.self, EchoMarkupTag.self, LoudTag.self, SetTag.self, CautionTag.self,
                StuckTag.self,
            ])
    }

    private func render(_ source: String, _ globals: [String: LiquidValue] = [:], mode: SyntaxMode = .strict) throws
        -> String
    {
        try environment(mode).parse(source, name: "test").render(globals)
    }

    @Test func expressionsAreReadLeftToRight() throws {
        let globals: [String: LiquidValue] = ["product": ["title": "Hat", "tags": ["a", "b"]], "n": 3]
        #expect(try render("{% probe 'x', 2, product.title %}", globals) == "[x][2][Hat]")
        #expect(try render("{% probe product.tags[1] and (1..n) %}", globals) == "[b][1..3]")
        #expect(try render("{% probe size: product.tags.size %}", globals) == "[2]")
        #expect(try render("{% probe true nil -1.5 %}") == "[true][][-1.5]")
    }

    @Test func theWholeMarkupAndWhereItIsAreKnown() throws {
        let output = try render("\n  {%  echo_markup  a  b %}")
        #expect(output == "\n  echo_markup <a  b > 2:3 strict true 0")
    }

    @Test func filteredExpressionsReadTheRestOfTheMarkup() throws {
        #expect(try render("{% loud product.title | append: '!' %}", ["product": ["title": "hat"]]) == "HAT!")
        #expect(try render("{% loud %}") == "")
        #expect(try render("{% set x = 'a' | upcase %}{{ x }}") == "A")
    }

    @Test func undefinedFiltersFollowTheSyntaxMode() throws {
        let error = thrownLiquidError { try render("{% loud 'a' | nope %}") }
        #expect(error?.kind == .undefinedFilter)
        #expect(error?.location?.column == 15)
        #expect(try render("{% loud 'a' | nope %}", mode: .lax) == "A")
        let warned = try environment(.warn).parse("{% loud 'a' | nope %}")
        #expect(warned.warnings.map(\.message) == ["Undefined filter 'nope'"])
    }

    @Test func strictModeRejectsWhatTheGrammarCannotRead() throws {
        let unreadable = thrownLiquidError { try render("{% probe @title %}") }
        #expect(unreadable?.kind == .syntax)
        #expect(unreadable?.location?.column == 10)
        let trailing = thrownLiquidError { try environment().parse("{% set x = 1 %}{% loud 'a' 'b' %}") }
        #expect(trailing?.message == "Expected the end of the markup but found ''b''")
    }

    @Test func laxModesReadExpressionsAsShopifysLaxParserDoes() throws {
        let globals: [String: LiquidValue] = ["title": "Hat"]
        #expect(try render("{% probe @title %}", globals, mode: .lax) == "[Hat]")
        let warned = try environment(.warn).parse("{% probe @title, 'b' %}")
        #expect(try warned.render(globals) == "[Hat][b]")
        #expect(warned.warnings.count == 1)
        #expect(warned.warnings.first?.location?.column == 10)
        let nothing = thrownLiquidError { try environment(.lax).parse("{% probe | %}") }
        #expect(nothing?.message == "Expected an expression")
    }

    @Test func expectEndIgnoresTheRestOutsideStrictMode() throws {
        let tag = "{% set x = 1 %}{% hostile nothing 1 2 %}"
        let strict = thrownLiquidError { try ExtensionTesting.environment().parse(tag) }
        #expect(strict?.kind == .syntax)
        #expect(strict?.location?.column == 37)
        #expect(try ExtensionTesting.render(tag, in: ExtensionTesting.environment(.lax)) == "")
        let warned = try ExtensionTesting.environment(.warn).parse(tag)
        #expect(warned.warnings.map(\.message) == ["Expected the end of the markup but found '2'"])
    }

    @Test func wordsAndPunctuationAreReadOnlyWhenTheyComeNext() throws {
        let missing = thrownLiquidError { try render("{% set 1 = 2 %}") }
        #expect(missing?.message == "Expected 'set name = value'")
        #expect(missing?.location?.column == 8)
        let noEquals = thrownLiquidError { try render("{% set x 2 %}") }
        #expect(noEquals?.location?.column == 10)
        #expect(try render("{% probe %}") == "")
    }

    @Test func conditionsReadTheRestOfTheMarkup() throws {
        let environment = try ExtensionTesting.environment()
        let source = "{% only_if a > 1 and b %}yes{% otherwise %}no{% endonly_if %}"
        #expect(try ExtensionTesting.render(source, ["a": 2, "b": true], in: environment) == "yes")
        #expect(try ExtensionTesting.render(source, ["a": 1, "b": true], in: environment) == "no")
        let invalid = thrownLiquidError { try environment.parse("{% only_if a > %}{% endonly_if %}") }
        #expect(invalid?.kind == .syntax)
        let lax = try ExtensionTesting.environment(.lax)
        #expect(try ExtensionTesting.render("{% only_if a > %}y{% endonly_if %}", ["a": 1], in: lax) == "")
    }

    @Test func expressionsNestWithinTheParseDepth() throws {
        let limits = LiquidLimits(maxParseDepth: 8, maxRenderDuration: nil)
        let deep = String(repeating: "[", count: 10) + "'k'" + String(repeating: "]", count: 10)
        let strict = thrownLiquidError { try environment(limits: limits).parse("{% probe a\(deep) %}") }
        #expect(strict?.kind == .limitExceeded(.parseDepth))
        let lax = thrownLiquidError { try environment(.lax, limits: limits).parse("{% probe @a\(deep) %}") }
        #expect(lax?.kind == .limitExceeded(.parseDepth))
        let filtered = thrownLiquidError { try environment(limits: limits).parse("{% loud a\(deep) %}") }
        #expect(filtered?.kind == .limitExceeded(.parseDepth))
    }

    @Test func errorsAreLocated() throws {
        let environment = try environment()
        let own = thrownLiquidError { try environment.parse("ab\n {% complain here %}", name: "page") }
        #expect(own?.message == "complaint")
        #expect(own?.location?.templateName == "page")
        #expect(own?.location?.line == 2)
        #expect(own?.location?.column == 19)
        let unlocated = thrownLiquidError { try environment.parse("ab\n {% complain unlocated %}") }
        #expect(unlocated?.kind == .argument)
        #expect(unlocated?.location?.column == 2)
        let foreign = thrownLiquidError { try environment.parse("{% complain foreign %}") }
        #expect(foreign?.kind == .syntax)
        #expect(foreign?.message == "unreadable markup")
        #expect(foreign?.location?.offset == 0)
        let elsewhere = thrownLiquidError { try environment.parse("{% complain elsewhere %}") }
        #expect(elsewhere?.location?.templateName == "other")
    }

    @Test func hostsRecordWarningsInWarnModeOnly() throws {
        let warned = try environment(.warn).parse("{% caution %}\n  {% caution maybe %}")
        #expect(warned.warnings.map(\.message) == ["'maybe' is probably a mistake"])
        #expect(warned.warnings.first?.location?.line == 2)
        #expect(warned.warnings.first?.location?.column == 20)
        #expect(try environment(.lax).parse("{% caution maybe %}").warnings.isEmpty)
        #expect(try environment().parse("{% caution maybe %}").warnings.isEmpty)
    }

    @Test func hostWarningsCountTowardsTheCap() throws {
        let source = String(repeating: "{% caution maybe %}", count: 150)
        let warned = try environment(.warn).parse(source)
        #expect(warned.warnings.count == 100)
        #expect(warned.omittedWarningCount == 50)
    }

    @Test func aLoopThatReadsNothingIsEnded() throws {
        #expect(try render("{% stuck ,, , %}") == "3")
        let strict = thrownLiquidError { try environment().parse("{% stuck , x , %}") }
        #expect(strict?.kind == .syntax)
        #expect(strict?.location?.column == 12)
        #expect(try render("{% stuck , x , %}", mode: .lax) == "1")
    }

    @Test func customTagsWorkInsideTheLiquidTag() throws {
        let source = "{% liquid\nset x = 'hi'\nloud x\nrepeat 2\necho index\nendrepeat\n%}"
        #expect(try ExtensionTesting.render(source) == "HI12")
    }
}
