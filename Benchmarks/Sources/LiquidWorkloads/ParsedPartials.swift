import Liquid

/// A partial source that hands out templates parsed ahead of time, the way a host caches its partials.
public struct ParsedPartials: PartialSource {
    private let templates: [String: Template]

    /// Parses every partial with `environment`.
    ///
    /// - Parameters:
    ///   - sources: The partials' sources, by name.
    ///   - environment: The environment to parse them with.
    /// - Throws: ``LiquidError`` when a partial does not parse.
    public init(_ sources: [String: String], environment: Environment) throws {
        var templates: [String: Template] = [:]
        for (name, source) in sources {
            templates[name] = try environment.parse(source, name: name)
        }
        self.templates = templates
    }

    /// The parsed partial called `name`.
    ///
    /// - Parameter name: The name the template gives.
    /// - Returns: The parsed partial, or `nil`.
    public func partial(named name: String) -> PartialContent? {
        templates[name].map(PartialContent.template)
    }
}
