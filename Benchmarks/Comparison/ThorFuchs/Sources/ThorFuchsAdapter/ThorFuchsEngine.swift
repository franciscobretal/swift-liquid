import ComparisonSupport
import LiquidWorkloads
import ThorFuchsLiquid

/// Swift-Liquid by Thorsten Fuchs (github.com/ThorFuchs/Swift-Liquid), Apache-2.0.
public struct ThorFuchsEngine: ComparedEngine {
    /// The name its benchmarks are recorded under.
    public static let name = "thorfuchs-swift-liquid"

    /// A parsed template and its parsed partials.
    public struct Parsed: Sendable {
        let template: LiquidTemplate
        let partials: [String: LiquidTemplate]
    }

    private let engine: LiquidEngine
    private let context: LiquidObject

    /// Reads the catalog with the engine's own JSON reader.
    ///
    /// - Throws: Its error when the catalog does not read as an object.
    public init() throws {
        // Its defaults stop at 100,000 loop iterations and context values, fewer than the catalog holds.
        let limits = LiquidLimits(loopIterations: 1_000_000, renderSteps: 100_000_000, contextValues: 10_000_000)
        engine = LiquidEngine(limits: limits)
        guard case .object(let object) = try LiquidValue(json: Catalog.json) else {
            throw ComparisonError.notAnObject
        }
        context = object
    }

    /// Every workload runs.
    ///
    /// - Parameter workload: The workload.
    /// - Returns: `nil`.
    public static func unsupported(_ workload: Workload) -> String? {
        nil
    }

    /// The workload itself: the engine parses from source.
    ///
    /// - Parameter workload: The workload.
    /// - Returns: The workload.
    public func source(for workload: Workload) -> Workload {
        workload
    }

    /// Parses the template and its partials.
    ///
    /// - Parameter workload: The workload.
    /// - Returns: The parsed template and partials.
    /// - Throws: The engine's syntax error.
    public func parse(_ workload: Workload) async throws -> Parsed {
        var partials: [String: LiquidTemplate] = [:]
        for (name, source) in workload.partials {
            partials[name] = try LiquidTemplate(source, limits: engine.limits)
        }
        return Parsed(template: try LiquidTemplate(workload.source, limits: engine.limits), partials: partials)
    }

    /// Renders the template with the catalog.
    ///
    /// - Parameter parsed: The parsed template and partials.
    /// - Returns: The output.
    /// - Throws: The engine's render error.
    public func render(_ parsed: Parsed) async throws -> String {
        try await engine.render(parsed.template, context: context, templates: parsed.partials)
    }
}
