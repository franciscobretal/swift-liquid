import Liquid

/// A workload ready to render: its environment, with its partials parsed, and its template parsed.
public struct PreparedWorkload: Sendable {
    /// The workload.
    public let workload: Workload
    /// The environment its template and partials were parsed with.
    public let environment: Environment
    /// The parsed template.
    public let template: Template

    /// Parses `workload`'s partials and template in an environment configured by `outputEscaping`.
    ///
    /// - Parameters:
    ///   - workload: The workload.
    ///   - outputEscaping: Whether output is HTML-escaped; the engine's default escapes it.
    /// - Throws: ``LiquidError`` when the template or a partial does not parse.
    public init(_ workload: Workload, outputEscaping: OutputEscaping = .html) throws {
        let base = Environment(outputEscaping: outputEscaping)
        let partials = try ParsedPartials(workload.partials, environment: base)
        self.workload = workload
        environment = Environment(outputEscaping: outputEscaping, partials: partials)
        template = try environment.parse(workload.source, name: workload.name)
    }

    /// Parses the template again, with its partials, as a host does for a template it has not cached.
    ///
    /// - Returns: The template.
    /// - Throws: ``LiquidError`` when it does not parse.
    public func parse() throws -> Template {
        for (name, source) in workload.partials {
            _ = try environment.parse(source, name: name)
        }
        return try environment.parse(workload.source, name: workload.name)
    }

    /// Renders the template with `globals`.
    ///
    /// - Parameter globals: The catalog's globals.
    /// - Returns: The output.
    /// - Throws: ``LiquidError`` when the render fails.
    public func render(_ globals: [String: LiquidValue]) throws -> String {
        try template.render(globals)
    }

    /// Analyses the template, following its partials, as a host does before it accepts a template.
    ///
    /// - Returns: The analysis.
    public func analyze() -> TemplateAnalysis {
        template.analyze(followingPartials: true)
    }
}
