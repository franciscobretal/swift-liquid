import Liquid
import Testing

/// The runner's own judgement: what counts as passing a Golden Liquid test, and what the skip-list check reports, so
/// an empty skip list is not the only thing showing that both work.
@Suite("Golden Liquid runner")
struct GoldenRunnerTests {
    private struct UnrelatedError: Error {}

    private static func test(_ fields: [String: LiquidValue]) throws -> GoldenCase {
        var object = LiquidObject()
        object["name"] = "a test"
        object["template"] = "{{ 'a' | upcase }}"
        for (key, value) in fields {
            object[key] = value
        }
        return try #require(GoldenCase(.object(object)))
    }

    @Test func aValidTestPassesOnlyWithShopifysOutput() throws {
        let right = try Self.test(["result": "A"])
        let wrong = try Self.test(["result": "a"])
        #expect(GoldenResources.mismatch(right, GoldenResources.run(right)) == nil)
        #expect(GoldenResources.mismatch(wrong, GoldenResources.run(wrong)) != nil)
    }

    @Test func aValidTestPassesWithAnyOfItsResults() throws {
        let either = try Self.test(["results": ["b", "A"]])
        let neither = try Self.test(["results": ["b", "c"]])
        #expect(GoldenResources.mismatch(either, GoldenResources.run(either)) == nil)
        #expect(GoldenResources.mismatch(neither, GoldenResources.run(neither)) != nil)
    }

    @Test func aValidTestWithoutAnExpectedOutputIsReported() throws {
        let test = try Self.test([:])
        #expect(GoldenResources.mismatch(test, GoldenResources.run(test))?.contains("no expected output") == true)
    }

    @Test func aValidTestThatFailsIsReported() throws {
        let test = try Self.test(["template": "{{ 1 | divided_by: 0 }}", "result": ""])
        #expect(GoldenResources.run(test).failedStage == .render)
        #expect(GoldenResources.mismatch(test, GoldenResources.run(test)) != nil)
    }

    @Test func anInvalidTestPassesWhenItFailsToParseOrToRender() throws {
        let parse = try Self.test(["template": "{% if %}", "invalid": true, "tags": ["strict"]])
        let render = try Self.test(["template": "{{ 1 | divided_by: 0 }}", "invalid": true])
        #expect(GoldenResources.run(parse).failedStage == .parse)
        #expect(GoldenResources.mismatch(parse, GoldenResources.run(parse)) == nil)
        #expect(GoldenResources.mismatch(render, GoldenResources.run(render)) == nil)
    }

    @Test func anInvalidTestThatRendersIsReported() throws {
        let test = try Self.test(["invalid": true])
        #expect(GoldenResources.mismatch(test, GoldenResources.run(test)) != nil)
    }

    @Test func aBreachedLimitOrAnUnrelatedErrorDoesNotPassAnInvalidTest() throws {
        let test = try Self.test(["invalid": true])
        let limit = LiquidError(kind: .limitExceeded(.renderScore), message: "too much", location: nil)
        let syntax = LiquidError(kind: .syntax, message: "bad", location: nil)
        #expect(GoldenResources.mismatch(test, .failed(.render, limit)) != nil)
        #expect(GoldenResources.mismatch(test, .failed(.parse, UnrelatedError())) != nil)
        #expect(GoldenResources.mismatch(test, .failed(.parse, syntax)) == nil)
    }

    @Test func theSkipListCheckReportsEveryWayAnEntryCanBeWrong() throws {
        let passing = try Self.test(["result": "A"])
        let failing = try Self.test(["template": "{{ 1 | divided_by: 0 }}", "result": ""])
        let tests = [passing.name: passing, "failing": failing]
        let entry = { (name: String, fails: GoldenStage?, reason: String) in
            GoldenResources.problems(with: SkippedCase(name: name, fails: fails, reason: reason), in: tests)
        }
        #expect(entry("failing", .render, "a reason").isEmpty)
        #expect(entry("missing", .render, "a reason") == ["no such test"])
        #expect(entry(passing.name, nil, "a reason").count == 1)
        #expect(entry("failing", .parse, "a reason").count == 1)
        #expect(entry("failing", .render, "").count == 1)
    }

    @Test func theSuiteKeepsNestedKeysInOrderAndRejectsMalformedText() throws {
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
