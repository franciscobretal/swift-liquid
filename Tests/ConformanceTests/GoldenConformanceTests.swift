import Foundation
import Liquid
import Testing

/// Golden Liquid (github.com/jg-rp/golden-liquid, MIT, vendored with its licence in `Resources/`), rendered through
/// the public API with Shopify's behaviour: lax unless a test is tagged `strict`, no output escaping, the test's data
/// and partials. A valid template must render Shopify's output; an invalid one must fail to parse or to render.
///
/// Tests where this library deliberately differs from Shopify are listed with a reason in
/// `Resources/skip-list.json`. Tests tagged `strict2` exercise a mode Shopify added after 5.10 and this library does
/// not have, so they are skipped too.
@Suite("Golden Liquid")
struct GoldenConformanceTests {
    private static let suite = Result { try GoldenSuite.load() }
    private static let skipped = Result { try GoldenResources.load([SkippedCase].self, "skip-list") }

    @Test func everyCaseOutsideTheSkipListRendersAsShopifyDoes() throws {
        let skipped = Set(try Self.skipped.get().map(\.name))
        let tests = try Self.suite.get().filter { !$0.isStrict2 && !skipped.contains($0.name) }
        for test in tests {
            if let mismatch = GoldenResources.mismatch(test, GoldenResources.run(test)) {
                Issue.record("\(test.name): \(mismatch)")
            }
        }
        #expect(tests.count > 1_000)
    }

    /// The numbers the Shopify Compatibility article and the README give, so updating the suite updates them too.
    @Test func theSuiteHoldsTheCasesTheDocumentationCounts() throws {
        let tests = try Self.suite.get()
        let run = tests.filter { !$0.isStrict2 }
        let outcomes = run.map(GoldenResources.run)
        #expect(tests.count == 1_134)
        #expect(run.count == 1_132)
        #expect(outcomes.filter { $0.failedStage == nil }.count == 1_005)
        #expect(outcomes.filter { $0.failedStage == .parse }.count == 30)
        #expect(outcomes.filter { $0.failedStage == .render }.count == 97)
        #expect(try Self.skipped.get().isEmpty)
    }

    /// The skip list must not outlive what it excuses: every entry names a test that exists and still fails, at the
    /// stage the entry gives.
    @Test func everySkippedCaseExistsAndStillFails() throws {
        let tests = Dictionary(try Self.suite.get().map { ($0.name, $0) }) { first, _ in first }
        for entry in try Self.skipped.get() {
            guard let test = tests[entry.name] else {
                Issue.record("no such test: \(entry.name)")
                continue
            }
            let outcome = GoldenResources.run(test)
            #expect(GoldenResources.mismatch(test, outcome) != nil, "now passes, remove it: \(entry.name)")
            #expect(outcome.failedStage == entry.fails, "fails elsewhere than the entry says: \(entry.name)")
            #expect(!entry.reason.isEmpty, "no reason given: \(entry.name)")
        }
    }

    /// An entry reads as the Shopify Compatibility article shows it, with or without the stage it fails at.
    @Test func aSkipListEntryReadsTheStageItFailsAt() throws {
        let entries = """
            [{"name": "a", "fails": "render", "reason": "r"}, {"name": "b", "fails": "parse", "reason": "r"},
             {"name": "c", "reason": "r"}]
            """
        let decoded = try JSONDecoder().decode([SkippedCase].self, from: Data(entries.utf8))
        #expect(decoded.map(\.fails) == [.render, .parse, nil])
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(
                [SkippedCase].self, from: Data(#"[{"name": "d", "fails": "lex", "reason": "r"}]"#.utf8))
        }
    }
}
