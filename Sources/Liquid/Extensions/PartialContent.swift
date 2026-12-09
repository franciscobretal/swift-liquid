/// A partial as a ``PartialSource`` returns it.
///
/// New cases may be added in 0.x releases: a `switch` over this enum outside the library needs a `default` branch.
public enum PartialContent: Sendable {
    /// A template the host has already parsed, typically from its own cache.
    case template(Template)
    /// Source text that the engine parses with the rendering environment.
    case source(String)
}
