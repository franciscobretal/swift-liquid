import Liquid
import LiquidTestSupport

/// Analyses templates for the tests.
enum AnalysisTesting {
    static func environment(
        _ mode: SyntaxMode = .strict, limits: LiquidLimits = .untimed, partials: [String: String] = [:],
        tags: [any LiquidTag.Type] = ExtensionTesting.tags
    ) throws -> Environment {
        try Environment(limits: limits, syntax: mode, tags: tags, partials: Rendering.Partials(partials))
    }

    static func analyze(
        _ source: String, _ mode: SyntaxMode = .strict, partials: [String: String] = [:],
        following: Bool = false, limits: LiquidLimits = .untimed
    ) throws -> TemplateAnalysis {
        let environment = try environment(mode, limits: limits, partials: partials)
        return try environment.parse(source, name: "test").analyze(followingPartials: following)
    }

    /// The global reads of `source`, as written.
    static func globals(_ source: String, _ mode: SyntaxMode = .strict, partials: [String: String] = [:])
        throws -> [String]
    {
        try analyze(source, mode, partials: partials, following: !partials.isEmpty).globals.map(\.lookup.description)
    }

    /// The local reads of `source`, as written.
    static func locals(_ source: String, _ mode: SyntaxMode = .strict, partials: [String: String] = [:])
        throws -> [String]
    {
        try analyze(source, mode, partials: partials, following: !partials.isEmpty).locals.map(\.lookup.description)
    }
}
