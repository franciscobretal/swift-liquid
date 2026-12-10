import Liquid
import LiquidWorkloads

/// This library, configured as the other engines behave: no automatic escaping.
public struct SwiftLiquidEngine: ComparedEngine {
    /// The name its benchmarks are recorded under.
    public static let name = "swift-liquid"

    private let globals: [String: LiquidValue]

    /// Decodes the catalog.
    ///
    /// - Throws: `DecodingError` when the catalog does not decode.
    public init() throws {
        globals = try CatalogDecoder.globals(from: Catalog.json)
    }

    /// Every workload runs.
    ///
    /// - Parameter workload: The workload.
    /// - Returns: `nil`.
    public static func unsupported(_ workload: Workload) -> String? {
        nil
    }

    /// Builds the environment, with the partials it renders, once.
    ///
    /// - Parameter workload: The workload.
    /// - Returns: The workload with its environment.
    /// - Throws: ``LiquidError`` when it does not parse.
    public func source(for workload: Workload) throws -> PreparedWorkload {
        try PreparedWorkload(workload, outputEscaping: .none)
    }

    /// Parses the template and its partials with the prepared environment.
    ///
    /// - Parameter source: The prepared workload.
    /// - Returns: The parsed template.
    /// - Throws: ``LiquidError`` when it does not parse.
    public func parse(_ source: PreparedWorkload) async throws -> Template {
        try source.parse()
    }

    /// Renders the template with the catalog.
    ///
    /// - Parameter parsed: The parsed template.
    /// - Returns: The output.
    /// - Throws: ``LiquidError`` when the render fails.
    public func render(_ parsed: Template) async throws -> String {
        try parsed.render(globals)
    }
}
