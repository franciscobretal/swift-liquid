import Foundation
import Liquid
import Testing

/// The vendored Golden Liquid suite and the list of tests skipped from it.
enum GoldenResources {
    /// The environment a test parses with: lax unless the test is tagged `strict`, with the standard filters.
    static func environment(strict: Bool) -> Environment {
        Environment(syntax: strict ? .strict : .lax)
    }

    static func load<Value: Decodable>(_ type: Value.Type, _ resource: String) throws -> Value {
        let url = try #require(
            Bundle.module.url(forResource: resource, withExtension: "json", subdirectory: "Resources"))
        return try JSONDecoder().decode(type, from: Data(contentsOf: url))
    }
}
