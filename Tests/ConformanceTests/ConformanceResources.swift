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

    /// `Resources/<resource>.json` read as JSON, with its objects' keys in order.
    static func orderedJSON(_ resource: String) throws -> LiquidValue {
        try OrderedJSON.parse(String(decoding: try data(resource), as: UTF8.self))
    }

    /// The skip list's entries for `suite`.
    static func skipped(from suite: ConformanceSuite) throws -> [SkippedCase] {
        try JSONDecoder().decode([SkippedCase].self, from: data("skip-list")).filter { $0.suite == suite }
    }
}
