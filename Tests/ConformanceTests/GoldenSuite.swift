import Liquid

/// The vendored Golden Liquid file, `{"description": …, "tests": […]}`, read with its objects' keys in order: tests
/// such as `first of a hash` depend on it.
enum GoldenSuite {
    /// Every test in the file, `strict2` ones included.
    static func load() throws -> [GoldenCase] {
        guard case .object(let root) = try ConformanceResources.orderedJSON("golden_liquid"),
            case .array(let tests) = root["tests"]
        else {
            return []
        }
        return tests.compactMap(GoldenCase.init)
    }
}
