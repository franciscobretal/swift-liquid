import LiquidWorkloads

/// An engine the workloads run on. Its benchmarks measure ``parse(_:)`` and ``render(_:)`` only: everything else is
/// done once per workload, in ``source(for:)``, before measuring.
public protocol ComparedEngine: Sendable {
    /// What ``parse(_:)`` starts from: the workload's sources and anything the engine builds once to parse them.
    associatedtype Source: Sendable
    /// A workload's template, with its partials, as the engine parses it.
    associatedtype Parsed: Sendable

    /// The name the engine's benchmarks are recorded under.
    static var name: String { get }

    /// Why the engine cannot run `workload` at all, or `nil` when it can. Only a missing capability belongs here;
    /// a render whose output differs is found by comparing it, in each render benchmark's setup.
    ///
    /// - Parameter workload: The workload.
    /// - Returns: The reason, or `nil`.
    static func unsupported(_ workload: Workload) -> String?

    /// Prepares a workload for parsing, outside the measurement.
    ///
    /// - Parameter workload: The workload, already ``Workload/explicitlyEscaped``.
    /// - Returns: What ``parse(_:)`` starts from.
    /// - Throws: The engine's error when it cannot be prepared.
    func source(for workload: Workload) throws -> Source

    /// Parses the workload's template and partials.
    ///
    /// - Parameter source: What ``source(for:)`` returned.
    /// - Returns: The parsed template.
    /// - Throws: The engine's error when the template does not parse.
    func parse(_ source: Source) async throws -> Parsed

    /// Renders a parsed workload with the catalog.
    ///
    /// - Parameter parsed: What ``parse(_:)`` returned.
    /// - Returns: The output.
    /// - Throws: The engine's error when the render fails.
    func render(_ parsed: Parsed) async throws -> String
}

extension ComparedEngine {
    /// Prepares, parses and renders `workload`, as the benchmarks do but unmeasured.
    ///
    /// - Parameter workload: The workload, not yet escaped.
    /// - Returns: The output.
    /// - Throws: The engine's error.
    public func output(of workload: Workload) async throws -> String {
        try await render(try await parse(try source(for: workload.explicitlyEscaped)))
    }
}
