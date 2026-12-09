import Liquid
import Testing

/// Golden Liquid (github.com/jg-rp/golden-liquid, MIT, vendored with its licence in `Resources/`), run parse-only:
/// a valid template must parse, in lax mode unless the test is tagged `strict`, and an invalid one must not.
///
/// Tests that fail only when rendering, or where this library deliberately differs from Shopify, are listed with a
/// reason in `Resources/skip-list.json`. Tests tagged `strict2` exercise a mode Shopify added after 5.10 and this
/// library does not have, so they are skipped too.
@Suite("Golden Liquid")
struct GoldenConformanceTests {
    private static let suite = Result { try GoldenResources.load(GoldenSuite.self, "golden_liquid") }
    private static let skipped = Result { try GoldenResources.load([SkippedCase].self, "skip-list") }

    /// Whether parsing `test` turns out as the suite expects.
    private static func passes(_ test: GoldenCase) -> Bool {
        let environment = GoldenResources.environment(strict: test.isStrict)
        do {
            _ = try environment.parse(test.template, name: test.name)
            return !test.expectsError
        } catch {
            return test.expectsError
        }
    }

    @Test func everyCaseOutsideTheSkipListParsesAsExpected() throws {
        let skipped = Set(try Self.skipped.get().map(\.name))
        let tests = try Self.suite.get().tests.filter { !$0.isStrict2 && !skipped.contains($0.name) }
        let failures = tests.filter { !Self.passes($0) }
        for failure in failures {
            Issue.record("\(failure.expectsError ? "parsed" : "rejected"): \(failure.name): \(failure.template)")
        }
        #expect(tests.count > 1_000)
    }

    /// The skip list must not outlive what it excuses: every entry names a test that exists and still fails.
    @Test func everySkippedCaseExistsAndStillFails() throws {
        let tests = Dictionary(try Self.suite.get().tests.map { ($0.name, $0) }) { first, _ in first }
        for entry in try Self.skipped.get() {
            guard let test = tests[entry.name] else {
                Issue.record("no such test: \(entry.name)")
                continue
            }
            #expect(!Self.passes(test), "now passes, remove it from the skip list: \(entry.name)")
            #expect(!entry.reason.isEmpty, "no reason given: \(entry.name)")
        }
    }
}
