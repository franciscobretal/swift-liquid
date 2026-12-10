import Liquid
import Testing

/// How the runner reads a liquid-spec case: the modes it runs in, the category that keeps it from running, its
/// expectation, its test objects and its partials.
@Suite("liquid-spec cases")
struct LiquidSpecCaseTests {
    private static func test(_ fields: [String: LiquidValue]) throws -> LiquidSpecCase {
        var object: LiquidObject = ["name": "a case", "template": "{{ x }}", "expected": ""]
        for (key, value) in fields {
            object[key] = value
        }
        return try #require(LiquidSpecCase(.object(object)))
    }

    private static func render(_ template: String, _ environment: LiquidValue) throws -> String {
        let run = try #require(try test(["template": .string(template), "environment": environment]).runs.first)
        return try ConformanceRunner.environment(for: run).parse(template).render(run.data)
    }

    @Test func aCaseWithoutANameOrTemplateIsNotRead() {
        #expect(LiquidSpecCase(.object(["template": "x"])) == nil)
        #expect(LiquidSpecCase(.object(["name": "x"])) == nil)
        #expect(LiquidSpecCase("x") == nil)
    }

    @Test func modesAreTheOnesLiquidSpecPicksForStrictAndLax() throws {
        #expect(try Self.test([:]).syntaxModes == [.strict])
        #expect(try Self.test(["error_modes": ["lax"]]).syntaxModes == [.lax])
        #expect(try Self.test(["error_modes": ["strict2", "strict"]]).syntaxModes == [.strict])
        #expect(try Self.test(["error_modes": ["lax", "strict"]]).syntaxModes == [.strict, .lax])
        #expect(try Self.test(["error_modes": ["strict2"]]).syntaxModes.isEmpty)
        #expect(try Self.test(["error_modes": ["warn"]]).syntaxModes.isEmpty)
        #expect(try Self.test(["features": ["lax_parsing"]]).syntaxModes == [.lax])
    }

    @Test func aCaseDeclaringSeveralModesNamesEachRunAfterItsMode() throws {
        let runs = try Self.test(["error_modes": ["lax", "strict"]]).runs
        #expect(runs.map(\.name) == ["a case [error_mode=strict]", "a case [error_mode=lax]"])
        #expect(try Self.test(["error_modes": ["lax"]]).runs.map(\.name) == ["a case"])
        #expect(
            try Self.test(["error_modes": ["strict2", "strict"]]).runs.map(\.name) == ["a case [error_mode=strict]"])
        #expect(try Self.test(["error_modes": ["strict2"]]).runs.isEmpty)
        #expect(try Self.test([:]).runs.first?.now == LiquidSpecCase.now)
    }

    @Test func theExpectationIsAnErrorAnOutputOrAPattern() throws {
        let error = try Self.test(["errors": ["render_error": ["Divided by 0"], "line": 2]])
        let render = ExpectedError(stage: .render, line: 2, messages: ["divided by 0"])
        #expect(error.runs.first.map { "\($0.expectation)" } == "\(ConformanceExpectation.error(render))")
        let parse = try Self.test(["errors": ["parse_error": ["Nesting too deep"]]])
        guard case .error(let parsed) = try #require(parse.runs.first).expectation else {
            Issue.record("a parse error case expects no error")
            return
        }
        #expect(parsed == ExpectedError(stage: .parse, messages: ["nesting too deep"]))
        #expect(parsed.isNestingTooDeep)
        let output = try Self.test(["expected": "x"])
        #expect(output.runs.first.map { "\($0.expectation)" } == #"output(["x"])"#)
        let pattern = try Self.test(["expected_pattern": "^x$"])
        #expect(pattern.runs.first.map { "\($0.expectation)" } == #"outputMatching("^x$")"#)
        let inline = try Self.test(["errors": ["output": ["error"]]])
        #expect(inline.runs.first.map { "\($0.expectation)" } == #"output([""])"#)
    }

    @Test func aCaseFallsInTheFirstCategoryThatExcludesIt() throws {
        #expect(LiquidSpecExclusion.of(try Self.test([:])) == nil)
        #expect(LiquidSpecExclusion.of(try Self.test(["features": ["drops", "lax_parsing", "core"]])) == nil)
        #expect(LiquidSpecExclusion.of(try Self.test(["render_errors": true])) == .inlineErrors)
        #expect(
            LiquidSpecExclusion.of(try Self.test(["render_errors": true, "features": ["ruby_types"]])) == .inlineErrors)
        #expect(LiquidSpecExclusion.of(try Self.test(["error_modes": ["strict2"]])) == .strict2)
        #expect(LiquidSpecExclusion.of(try Self.test(["features": ["strict2_blank_body_errors"]])) == .strict2)
        #expect(LiquidSpecExclusion.of(try Self.test(["features": ["shopify_filters"]])) == .platformSpecific)
        let tagged: [String: LiquidValue] = [
            "features": ["ruby_types", "ruby_drops", "drop_class_output", "range_resource_limits"]
        ]
        #expect(LiquidSpecExclusion.of(try Self.test(tagged)) == nil)
        #expect(LiquidSpecExclusion.of(try Self.test(["environment": ["x": "instantiate:ToSDrop"]])) == .rubyObjects)
        #expect(
            LiquidSpecExclusion.of(try Self.test(["environment": ["x": ["instantiate:ToSDrop:": [:]]]])) == .rubyObjects
        )
        #expect(
            LiquidSpecExclusion.of(try Self.test(["environment": [["a": "instantiate:Range.new(1)"]]])) == .rubyObjects)
        #expect(LiquidSpecExclusion.of(try Self.test(["environment": ["x": "instantiate:ErrorDrop"]])) == nil)
        #expect(LiquidSpecExclusion.of(try Self.test(["environment": ["x": "instantiate:NestedDrop"]])) == nil)
        #expect(LiquidSpecExclusion.of(try Self.test(["features": ["template_factory"]])) == .rubyObjects)
        #expect(LiquidSpecExclusion.of(try Self.test(["features": ["binary_data"]])) == .binaryData)
        #expect(LiquidSpecExclusion.of(try Self.test(["unportable": "a Ruby date"])) == .unportableData)
        #expect(
            LiquidSpecExclusion.of(try Self.test(["features": ["ruby_types"], "unportable": "a Ruby symbol"]))
                == .unportableData)
    }

    @Test func partialsAreFoundAsLiquidSpecsFileSystemFindsThem() throws {
        let files = LiquidSpecFileSystem(files: ["Product": "p", "card.liquid": "c", "_error-message": "gone"])
        #expect(try files.partial(named: "product").map { "\($0)" } == #"source("p")"#)
        #expect(try files.partial(named: "PRODUCT.liquid").map { "\($0)" } == #"source("p")"#)
        #expect(try files.partial(named: "card").map { "\($0)" } == #"source("c")"#)
        #expect(try files.partial(named: "_error-message") == nil)
        #expect(try files.partial(named: "missing") == nil)
    }

    @Test func testObjectsAreBuiltWhereverTheEnvironmentNamesThem() throws {
        #expect(try Self.render("{{ x }}", ["x": ["instantiate:BooleanDrop": ["value": true]]]) == "true")
        #expect(try Self.render("{{ x }}", ["x": ["instantiate:BooleanDrop:": ["value": false]]]) == "false")
        #expect(try Self.render("{{ x | plus: 1 }}", ["x": ["instantiate:NumberDrop": ["value": 41]]]) == "42")
        #expect(try Self.render("{{ x[0].y }}", ["x": [["y": "instantiate:StringDrop"]]]) == "")
        #expect(try Self.render("{{ x }}", ["x": ["instantiate:StringDrop": ["value": "s"]]]) == "s")
        #expect(try Self.render("{{ x }}", ["x": "instantiate:NoSuchDrop"]) == "instantiate:NoSuchDrop")
        #expect(try Self.render("{{ x.a }}", ["x": ["instantiate:NoSuchDrop": ["a": 1]]]) == "")
        #expect(try Self.render("{{ x.a }}", ["x": ["instantiate:A": 1, "a": 2]]) == "2")
        #expect(try Self.render("{{ x }}", ["x": "instantiate:StringDrop.new(text)"]) == "")
    }

    @Test func theStandardTestObjectsBehaveAsLiquidSpecDocumentsThem() throws {
        #expect(try Self.render("{% if x %}y{% else %}n{% endif %}", ["x": "instantiate:BooleanDrop"]) == "n")
        #expect(
            try Self.render("{{ x.echo_42 }} {{ x.square_5 }} {{ x.double_7 }}", ["x": "instantiate:MethodDrop"])
                == "42 25 14")
        #expect(
            try Self.render(
                "{{ x.echo_ }}|{{ x.cube_2 }}|{{ x.echo_1a }}|{{ x.square_9999999999 }}|"
                    + "{{ x.double_9223372036854775807 }}",
                ["x": "instantiate:MethodDrop"]) == "||||")
        #expect(
            try Self.render(
                "{{ x[0] }} {{ x[5] }} {{ x[6] }} {{ x[-1] }} {{ x[-6] }} {{ x[-7] }} {{ x[1.5] }} {{ x['foo'] }}",
                ["x": "instantiate:IndexDrop"]) == "zero five unknown five zero unknown unknown foo")
        #expect(
            try Self.render(
                "{% for i in x %}{{ i }} {% endfor %}{{ x.size }} {{ x.first }} {{ x.last }}",
                ["x": "instantiate:SequenceDrop"])
                == "first second third 3 first third")
        #expect(try Self.render("{{ x }}{% if x %}y{% endif %}", ["x": "instantiate:NilDrop"]) == "")
        #expect(try Self.render("{{ x }}{% if x %}y{% endif %}", ["x": "instantiate:OpaqueDrop"]) == "opaquey")
        #expect(
            try Self.render(
                "{{ x }} {{ x.value }} {{ x.nested.nested }} {{ x.square.square }} {{ x.other }}",
                ["x": "instantiate:NestedDrop"])
                == "3 3 3 81 ")
        #expect(
            try Self.render("{{ x.square }}", ["x": ["instantiate:NestedDrop": ["value": .int(Int.max)]]]) == "")
        #expect(try Self.render("{{ x.anything }}", ["x": "instantiate:BooleanDrop"]) == "")
        #expect(try Self.render("{{ x.anything }}", ["x": "instantiate:NumberDrop"]) == "")
        #expect(try Self.render("{{ x.anything }}", ["x": "instantiate:StringDrop"]) == "")
    }

    @Test func everyCaseNamesItsSuiteAndFile() throws {
        let suite = try LiquidSpecSuite.load()
        #expect(!suite.cases.isEmpty)
        #expect(suite.cases.allSatisfy { !$0.suite.isEmpty && !$0.file.isEmpty })
    }
}
