import Foundation
import Liquid
import Testing

/// The vendored Golden Liquid file, `{"description": …, "tests": […]}`, read with its objects' keys in order: tests
/// such as `first of a hash` depend on it.
enum GoldenSuite {
    /// Every test in the file, `strict2` ones included.
    static func load() throws -> [GoldenCase] {
        let url = try #require(
            Bundle.module.url(forResource: "golden_liquid", withExtension: "json", subdirectory: "Resources"))
        let suite = try OrderedJSON.parse(String(decoding: try Data(contentsOf: url), as: UTF8.self))
        guard case .object(let root) = suite, case .array(let tests) = root["tests"] else {
            return []
        }
        return tests.compactMap(GoldenCase.init)
    }
}
