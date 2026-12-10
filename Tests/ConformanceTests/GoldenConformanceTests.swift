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
    private static let skipped = Result { try ConformanceResources.skipped(from: .goldenLiquid) }

    @Test func everyCaseOutsideTheSkipListRendersAsShopifyDoes() throws {
        let skipped = Set(try Self.skipped.get().map(\.name))
        let tests = try Self.suite.get().filter { !$0.isStrict2 && !skipped.contains($0.name) }.map(\.conformance)
        for test in tests {
            if let mismatch = ConformanceRunner.mismatch(test, ConformanceRunner.run(test)) {
                Issue.record("\(test.name): \(mismatch)")
            }
        }
        #expect(tests.count > 1_000)
    }

    /// The numbers the Shopify Compatibility article and the README give, so updating the suite updates them too.
    @Test func theSuiteHoldsTheCasesTheDocumentationCounts() throws {
        let tests = try Self.suite.get()
        let run = tests.filter { !$0.isStrict2 }
        let outcomes = run.map { ConformanceRunner.run($0.conformance) }
        #expect(tests.count == 1_134)
        #expect(run.count == 1_132)
        #expect(outcomes.filter { $0.failedStage == nil }.count == 1_005)
        #expect(outcomes.filter { $0.failedStage == .parse }.count == 25)
        #expect(outcomes.filter { $0.failedStage == .render }.count == 102)
        #expect(try Self.skipped.get().isEmpty)
    }

    /// The skip list must not outlive what it excuses: every entry names a test that exists and still fails, at the
    /// stage the entry gives.
    @Test func everySkippedCaseExistsAndStillFails() throws {
        let tests = Dictionary(try Self.suite.get().map { ($0.name, $0.conformance) }) { first, _ in first }
        for entry in try Self.skipped.get() {
            for problem in ConformanceRunner.problems(with: entry, in: tests) {
                Issue.record("\(entry.name): \(problem)")
            }
        }
    }
}
