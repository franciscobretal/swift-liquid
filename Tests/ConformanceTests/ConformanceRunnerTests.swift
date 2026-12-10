import Foundation
import Liquid
import Testing

/// The runner's own judgement: what counts as passing a conformance case, and what the skip-list check reports, so
/// an empty or short skip list is not the only thing showing that both work.
@Suite("Conformance runner")
struct ConformanceRunnerTests {
    private struct UnrelatedError: Error {}

    private static func test(
        _ expectation: ConformanceExpectation, template: String = "{{ 'a' | upcase }}", syntax: SyntaxMode = .lax
    ) -> ConformanceCase {
        ConformanceCase(
            name: "a test", template: template, data: [:], partials: GoldenPartials(sources: [:]), syntax: syntax,
            now: 0, expectation: expectation)
    }

    private static func mismatch(_ test: ConformanceCase) -> String? {
        ConformanceRunner.mismatch(test, ConformanceRunner.run(test))
    }

    @Test func aCaseThatRendersPassesOnlyWithShopifysOutput() {
        #expect(Self.mismatch(Self.test(.output(["A"]))) == nil)
        #expect(Self.mismatch(Self.test(.output(["a"]))) != nil)
    }

    @Test func aCaseThatRendersPassesWithAnyOfItsResults() {
        #expect(Self.mismatch(Self.test(.output(["b", "A"]))) == nil)
        #expect(Self.mismatch(Self.test(.output(["b", "c"]))) != nil)
    }

    @Test func aCaseWithoutAnExpectedOutputIsReported() {
        #expect(Self.mismatch(Self.test(.output([])))?.contains("no expected output") == true)
    }

    @Test func aCaseCheckedAgainstAPatternPassesOnlyWhenItMatches() {
        #expect(Self.mismatch(Self.test(.outputMatching("^[A-Z]$"))) == nil)
        #expect(Self.mismatch(Self.test(.outputMatching("^[a-z]$"))) != nil)
        #expect(Self.mismatch(Self.test(.outputMatching("("))) != nil)
    }

    @Test func aCaseThatRendersButFailsHereIsReported() {
        let test = Self.test(.output([""]), template: "{{ 1 | divided_by: 0 }}")
        #expect(ConformanceRunner.run(test).failedStage == .render)
        #expect(Self.mismatch(test) != nil)
    }

    @Test func anErrorCasePassesWhenItFailsToParseOrToRender() {
        let parse = Self.test(.error(ExpectedError()), template: "{% if %}", syntax: .strict)
        let render = Self.test(.error(ExpectedError()), template: "{{ 1 | divided_by: 0 }}")
        #expect(ConformanceRunner.run(parse).failedStage == .parse)
        #expect(Self.mismatch(parse) == nil)
        #expect(Self.mismatch(render) == nil)
    }

    @Test func anErrorCaseWithAStagePassesOnlyAtThatStage() {
        let parse = ExpectedError(stage: .parse)
        let render = ExpectedError(stage: .render)
        #expect(Self.mismatch(Self.test(.error(parse), template: "{% if %}", syntax: .strict)) == nil)
        #expect(Self.mismatch(Self.test(.error(render), template: "{{ 1 | divided_by: 0 }}")) == nil)
        #expect(
            Self.mismatch(Self.test(.error(render), template: "{% if %}", syntax: .strict))?
                .contains("where Shopify fails to render") == true)
        #expect(Self.mismatch(Self.test(.error(parse), template: "{{ 1 | divided_by: 0 }}")) != nil)
    }

    @Test func anErrorCaseWithALinePassesOnlyAtThatLine() {
        #expect(Self.mismatch(Self.test(.error(ExpectedError(line: 2)), template: "\n{{ 1 | divided_by: 0 }}")) == nil)
        #expect(
            Self.mismatch(Self.test(.error(ExpectedError(line: 1)), template: "\n{{ 1 | divided_by: 0 }}"))?.contains(
                "line 2") == true
        )
        let unlocated = LiquidError(kind: .render, message: "bad", location: nil)
        #expect(
            ConformanceRunner.mismatch(Self.test(.error(ExpectedError(line: 1))), .failed(.render, unlocated)) != nil)
    }

    @Test func anErrorCaseThatRendersIsReported() {
        #expect(Self.mismatch(Self.test(.error(ExpectedError()))) != nil)
    }

    /// A nesting limit stands for Shopify's own `Nesting too deep`, and only where Shopify raises that; any other
    /// limit is not an error Shopify raises.
    @Test func aBreachedLimitOrAnUnrelatedErrorDoesNotPassAnErrorCase() {
        let test = Self.test(.error(ExpectedError()))
        let tooDeep = Self.test(.error(ExpectedError(messages: ["Nesting Too Deep"])))
        let limit = LiquidError(kind: .limitExceeded(.renderScore), message: "too much", location: nil)
        let nesting = LiquidError(kind: .limitExceeded(.partialDepth), message: "too deep", location: nil)
        let parsing = LiquidError(kind: .limitExceeded(.parseDepth), message: "too deep", location: nil)
        #expect(ConformanceRunner.mismatch(tooDeep, .failed(.render, nesting)) == nil)
        #expect(ConformanceRunner.mismatch(tooDeep, .failed(.parse, parsing)) == nil)
        #expect(ConformanceRunner.mismatch(test, .failed(.render, nesting)) != nil)
        #expect(ConformanceRunner.mismatch(test, .failed(.parse, parsing)) != nil)
        #expect(ConformanceRunner.mismatch(tooDeep, .failed(.render, limit)) != nil)
        let syntax = LiquidError(kind: .syntax, message: "bad", location: nil)
        #expect(ConformanceRunner.mismatch(test, .failed(.render, limit)) != nil)
        #expect(ConformanceRunner.mismatch(test, .failed(.parse, UnrelatedError())) != nil)
        #expect(ConformanceRunner.mismatch(test, .failed(.parse, syntax)) == nil)
    }

    @Test func theSkipListCheckReportsEveryWayAnEntryCanBeWrong() {
        let passing = Self.test(.output(["A"]))
        let failing = Self.test(.output([""]), template: "{{ 1 | divided_by: 0 }}")
        let tests = ["passing": passing, "failing": failing]
        let entry = { (name: String, fails: FailureStage?, reason: String) in
            ConformanceRunner.problems(
                with: SkippedCase(suite: .liquidSpec, name: name, fails: fails, reason: reason), in: tests)
        }
        #expect(entry("failing", .render, "a reason").isEmpty)
        #expect(entry("missing", .render, "a reason") == ["no such test"])
        #expect(entry("passing", nil, "a reason").count == 1)
        #expect(entry("failing", .parse, "a reason").count == 1)
        #expect(entry("failing", .render, "").count == 1)
    }

    /// An entry reads as the Shopify Compatibility article shows it, with or without the stage it fails at.
    @Test func aSkipListEntryReadsItsSuiteAndTheStageItFailsAt() throws {
        let entries = """
            [{"suite": "golden-liquid", "name": "a", "fails": "render", "reason": "r"},
             {"suite": "liquid-spec", "name": "b", "fails": "parse", "reason": "r"},
             {"suite": "liquid-spec", "name": "c", "reason": "r"}]
            """
        let decoded = try JSONDecoder().decode([SkippedCase].self, from: Data(entries.utf8))
        #expect(decoded.map(\.fails) == [.render, .parse, nil])
        #expect(decoded.map(\.suite) == [.goldenLiquid, .liquidSpec, .liquidSpec])
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(
                [SkippedCase].self,
                from: Data(#"[{"suite": "liquid-spec", "name": "d", "fails": "lex", "reason": "r"}]"#.utf8))
        }
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode([SkippedCase].self, from: Data(#"[{"name": "e", "reason": "r"}]"#.utf8))
        }
    }

    @Test func theSuiteReaderKeepsNestedKeysInOrderAndRejectsMalformedText() throws {
        let nested = try OrderedJSON.parse(#"{"b": {"z": 1, "a": "😀"}}"#)
        guard case .object(let root) = nested, case .object(let inner) = root["b"] else {
            Issue.record("not an object: \(nested)")
            return
        }
        #expect(inner.map(\.key) == ["z", "a"])
        #expect(inner["a"] == "😀")
        #expect(throws: (any Error).self) { try OrderedJSON.parse(#""\ud83d""#) }
        #expect(throws: (any Error).self) { try OrderedJSON.parse(#""\ud83dA""#) }
        #expect(throws: (any Error).self) { try OrderedJSON.parse(#""\ud83dxx""#) }
    }

    @Test func theSuiteReaderStopsAtTheDecodingDepth() throws {
        let depth = LiquidValue.defaultMaxDecodingDepth
        let deepest = String(repeating: "[", count: depth) + String(repeating: "]", count: depth)
        let tooDeep = "[" + deepest + "]"
        _ = try OrderedJSON.parse(deepest)
        #expect(throws: (any Error).self) { try OrderedJSON.parse(tooDeep) }
    }
}
