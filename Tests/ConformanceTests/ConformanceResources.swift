import Foundation
import Liquid
import Testing

/// The files vendored in `Resources/`: the suites and the skip list.
enum ConformanceResources {
    /// The contents of `Resources/<resource>.json`.
    static func data(_ resource: String) throws -> Data {
        let url = try #require(
            Bundle.module.url(forResource: resource, withExtension: "json", subdirectory: "Resources"))
        return try Data(contentsOf: url)
    }

    /// `Resources/<resource>.json` read as JSON, with its objects' keys in order, as Ruby's hashes keep them: tests
    /// such as `first of a hash` depend on it.
    static func orderedJSON(_ resource: String) throws -> LiquidValue {
        try LiquidValue(json: try data(resource))
    }

    /// The skip list's entries for `suite`.
    static func skipped(from suite: ConformanceSuite) throws -> [SkippedCase] {
        try JSONDecoder().decode([SkippedCase].self, from: data("skip-list")).filter { $0.suite == suite }
    }
}
