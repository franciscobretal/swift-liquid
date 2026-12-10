/// A template, the partials it renders, and what about it is measured.
public struct Workload: Sendable {
    /// The name benchmarks and baselines are recorded under.
    public let name: String
    /// What real use the workload stands for.
    public let summary: String
    /// The template.
    public let source: String
    /// The partials `render` tags name, by name.
    public let partials: [String: String]
    /// Whether rendering is measured as well as parsing. A parse-only workload is only parsed.
    public let rendersToo: Bool

    /// Creates a workload.
    ///
    /// - Parameters:
    ///   - name: The name it is recorded under.
    ///   - summary: What it stands for.
    ///   - source: The template.
    ///   - partials: The partials it renders, by name.
    ///   - rendersToo: Whether rendering is measured as well as parsing.
    public init(
        name: String, summary: String, source: String, partials: [String: String] = [:], rendersToo: Bool = true
    ) {
        self.name = name
        self.summary = summary
        self.source = source
        self.partials = partials
        self.rendersToo = rendersToo
    }
}
