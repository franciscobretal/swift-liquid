/// A parsed template: immutable, `Sendable`, and safe to share between any number of tasks.
///
/// Make one with ``Environment/parse(_:name:)``, then render it as often as you like, from any number of tasks at
/// once:
///
/// ```swift
/// let template = try Environment().parse("<h1>{{ page.title }}</h1>", name: "page")
/// let html = try template.render(["page": ["title": "Installation"]])
/// // html == "<h1>Installation</h1>"
/// ```
///
/// Parse each source once and keep the template: it holds the syntax tree, so rendering it again costs no parsing.
/// A template renders with the environment it was parsed with: its limits, undefined-variable mode, escaping and
/// partials.
public struct Template: Sendable {
    /// What a template holds, behind one reference. A render keeps the template it is in, and puts another in its
    /// place for as long as it is inside a partial, so copying a template costs one reference count rather than one
    /// for each of its fields and its environment's.
    private final class Storage: Sendable {
        let name: String
        let source: String
        let environment: Environment
        let nodes: [Node]
        let warnings: [LiquidError]
        let omittedWarningCount: Int

        init(
            name: String, source: String, environment: Environment, nodes: [Node], warnings: [LiquidError],
            omittedWarningCount: Int
        ) {
            self.name = name
            self.source = source
            self.environment = environment
            self.nodes = nodes
            self.warnings = warnings
            self.omittedWarningCount = omittedWarningCount
        }
    }

    private let storage: Storage

    /// The name the template was parsed with, used in error locations.
    public var name: String {
        storage.name
    }

    /// The problems recovered from in ``SyntaxMode/warn``, in source order. Empty in the other modes.
    ///
    /// At most the first 100 are kept, so that a template cannot make the parser store one warning per tag;
    /// ``omittedWarningCount`` counts the rest.
    public var warnings: [LiquidError] {
        storage.warnings
    }

    /// How many warnings were recorded after the first 100 and not kept in ``warnings``.
    public var omittedWarningCount: Int {
        storage.omittedWarningCount
    }

    /// The root of the syntax tree.
    package var nodes: [Node] {
        storage.nodes
    }

    /// The environment the template was parsed with, and renders with.
    var environment: Environment {
        storage.environment
    }

    /// The source, kept to work out the line and column of a render error.
    var source: String {
        storage.source
    }

    init(
        name: String, source: String, environment: Environment, nodes: [Node], warnings: [LiquidError],
        omittedWarningCount: Int
    ) {
        storage = Storage(
            name: name, source: source, environment: environment, nodes: nodes, warnings: warnings,
            omittedWarningCount: omittedWarningCount)
    }

    /// Renders the template with `globals` as its variables.
    ///
    /// Rendering is synchronous and bounded: every limit of the environment's ``LiquidLimits`` is checked as the
    /// work happens, and breaching one throws at once. The template is not changed, so any number of renders may
    /// run at the same time.
    ///
    /// - Parameter globals: The variables the template reads, such as `["page": page]`. Every partial sees them
    ///   too, including one rendered with `render`, which does not see the caller's `assign`s.
    /// - Returns: The output.
    /// - Throws: ``LiquidError``: ``LiquidError/Kind/limitExceeded(_:)`` for a limit, located at the tag that
    ///   reached it; ``LiquidError/Kind/undefinedVariable`` in ``UndefinedMode/strict``; and errors of filters,
    ///   partials and comparisons, located where they happened.
    public func render(_ globals: [String: LiquidValue] = [:]) throws -> String {
        try render(globals, options: RenderOptions())
    }

    /// Renders the template with `globals`, with settings for this render only.
    ///
    /// - Parameters:
    ///   - globals: The variables the template reads.
    ///   - options: Limits, a deadline, and the moment and UTC offset filters use, for this render.
    /// - Returns: The output.
    /// - Throws: ``LiquidError`` as ``render(_:)`` does, and ``LiquidError/Kind/argument`` when
    ///   ``RenderOptions/utcOffset`` is out of range.
    public func render(_ globals: [String: LiquidValue] = [:], options: RenderOptions) throws -> String {
        var buffer = OutputBuffer()
        try render(globals, into: &buffer, options: options)
        return buffer.text
    }

    /// Renders the template with `globals`, appending the output to `buffer`.
    ///
    /// Only the bytes this render writes count against ``LiquidLimits/maxOutputBytes``. When the render throws,
    /// `buffer` keeps what was written before the error.
    ///
    /// - Parameters:
    ///   - globals: The variables the template reads.
    ///   - buffer: The buffer the output is appended to.
    ///   - options: Settings for this render only.
    /// - Throws: ``LiquidError`` as ``render(_:options:)`` does.
    public func render(
        _ globals: [String: LiquidValue] = [:], into buffer: inout OutputBuffer,
        options: RenderOptions = RenderOptions()
    ) throws {
        try Renderer.render(self, globals: globals, options: options, into: &buffer)
    }

    /// The line and column of `offset` in the source.
    func location(at offset: Int) -> TemplateLocation {
        var resolver = LocationResolver(source: Array(source.utf8), templateName: name)
        return resolver.location(at: offset)
    }
}
