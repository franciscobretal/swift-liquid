import Foundation
import Liquid
import Testing

/// Shopify's liquid-spec (github.com/Shopify/liquid-spec, MIT), converted to JSON by `scripts/convert-liquid-spec`
/// and vendored with its licence in `Resources/`, rendered through the public API with Shopify's behaviour: each
/// case in the modes liquid-spec picks for an engine with strict and lax parsing, with no output escaping, its data,
/// its standard test objects and its partials. A case must render Shopify's output, or fail where Shopify raises.
///
/// Whole categories of cases cannot run here, such as those needing Ruby's own types or inline errors; each is a
/// ``LiquidSpecExclusion``. Cases that run and do not pass are listed by name, with a reason, in
/// `Resources/skip-list.json`.
@Suite("liquid-spec")
struct LiquidSpecConformanceTests {
    private static let suite = Result { try LiquidSpecSuite.load() }
    private static let skipped = Result { try ConformanceResources.skipped(from: .liquidSpec) }

    /// Every run of every case outside the excluded categories.
    private static func runs() throws -> [ConformanceCase] {
        try suite.get().cases.filter { LiquidSpecExclusion.of($0) == nil }.flatMap(\.runs)
    }

    @Test func everyRunOutsideTheSkipListRendersAsShopifyDoes() throws {
        let skipped = Set(try Self.skipped.get().map(\.name))
        let runs = try Self.runs().filter { !skipped.contains($0.name) }
        for run in runs {
            if let mismatch = ConformanceRunner.mismatch(run, ConformanceRunner.run(run)) {
                Issue.record("\(run.name): \(mismatch)")
            }
        }
        #expect(runs.count > 2_500)
    }

    /// The numbers the Shopify Compatibility article and the README give, so updating the suite updates them too.
    @Test func theSuiteHoldsTheCasesTheDocumentationCounts() throws {
        let suite = try Self.suite.get()
        #expect(suite.commit == "84bf25e0edbca5f7e530574788b0f875ab331f50")
        #expect(
            suite.leftOut == [
                "parser_errors": 1_905, "shopify_production_recordings": 2_260, "shopify_theme_dawn": 26,
                "benchmarks": 10,
            ])
        #expect(suite.cases.count == 3_194)
        let excluded = Dictionary(grouping: suite.cases.compactMap(LiquidSpecExclusion.of)) { $0 }.mapValues(\.count)
        #expect(
            excluded == [
                .inlineErrors: 103, .strict2: 12, .platformSpecific: 13, .notInShopifyLiquid: 5, .rubyTypes: 297,
                .rubyObjects: 95, .binaryData: 5, .unportableData: 14,
            ])
        let runs = try Self.runs()
        let skipped = Set(try Self.skipped.get().map(\.name))
        let passing = runs.filter { ConformanceRunner.mismatch($0, ConformanceRunner.run($0)) == nil }
        #expect(suite.cases.count - excluded.values.reduce(0, +) == 2_650)
        #expect(runs.count == 2_661)
        #expect(passing.count == 2_616)
        #expect(skipped.count == 45)
    }

    /// The skip list must not outlive what it excuses: every entry names a run that exists and still fails, at the
    /// stage the entry gives, and no run is listed twice.
    @Test func everySkippedCaseExistsAndStillFails() throws {
        let runs = Dictionary(try Self.runs().map { ($0.name, $0) }) { first, _ in first }
        let entries = try Self.skipped.get()
        for entry in entries {
            for problem in ConformanceRunner.problems(with: entry, in: runs) {
                Issue.record("\(entry.name): \(problem)")
            }
        }
        #expect(Set(entries.map(\.name)).count == entries.count)
    }

    /// A feature the runner does not know would decide nothing, so a newer snapshot that adds one fails here
    /// until the feature is put in a category or among the ones that run.
    @Test func everyFeatureInTheSuiteIsRunOrExcluded() throws {
        let known = LiquidSpecExclusion.allCases.reduce(LiquidSpecExclusion.runnableFeatures) { $0.union($1.features) }
        let features = try Self.suite.get().cases.reduce(Set<String>()) { $0.union($1.features) }
        #expect(features.subtracting(known).isEmpty)
    }

    @Test func runNamesAreUnique() throws {
        let names = try Self.runs().map(\.name)
        #expect(Set(names).count == names.count)
    }
}
