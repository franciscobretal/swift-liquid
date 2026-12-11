/// The configuration templates are parsed and rendered with: limits, syntax and undefined-variable modes, escaping,
/// and the filters, tags and partials available.
///
/// An environment is an immutable `Sendable` value. Build one per configuration and share it: any number of tasks
/// may parse with the same environment at once.
///
/// ```swift
/// let environment = Environment(limits: LiquidLimits(maxSourceBytes: 64 * 1024), syntax: .warn)
/// let template = try environment.parse("{{ page.title }}", name: "docs/title")
/// let html = try template.render(["page": ["title": "Limits"]])
/// ```
///
/// A template renders with the environment it was parsed with.
///
/// The defaults suit templates your application did not write: every limit on, ``SyntaxMode/strict`` parsing and
/// ``OutputEscaping/html``. The last two differ from Shopify; `Environment(syntax: .lax, outputEscaping: .none)`
/// behaves as Shopify does.
///
/// Every environment defines the standard filters, which <doc:Filters> describes; a filter passed to it with a
/// standard filter's name replaces that filter, and of two filters passed with one name the last one wins. Custom
/// tags and blocks are added with ``init(limits:syntax:undefined:outputEscaping:filters:tags:partials:allowsInclude:)-(_,_,_,_,_,[LiquidTag.Type],_,_)``;
/// <doc:Extending> describes every extension point.
public struct Environment: Sendable {
    /// The bounds every parse and render runs within.
    public private(set) var limits: LiquidLimits
    /// How strictly templates are parsed.
    public let syntax: SyntaxMode
    /// What happens when a template reads a variable that does not exist.
    public let undefined: UndefinedMode
    /// Whether `{{ }}` output is escaped.
    public let outputEscaping: OutputEscaping
    /// Every filter available, the standard set and the host's, by name.
    public let filters: [String: Filter]
    /// The host's custom tags and blocks, by every name each is registered under.
    public private(set) var tags: [String: any LiquidTag.Type]
    /// The clauses of each custom block, by each name the block is registered under, read once when the environment
    /// is created.
    private(set) var clauseNames: [String: Set<String>] = [:]
    /// The custom blocks whose body is kept as written, by each name they are registered under, read once when the
    /// environment is created.
    private(set) var verbatimBlocks = VerbatimBlockTable()
    /// Where `render` and `include` find partials, if anywhere. Without a source, rendering a partial is an error.
    public let partials: (any PartialSource)?
    /// Whether templates may use `include`. Shopify deprecates `include` in favour of `render`, whose partials cannot
    /// read or change the caller's variables; an environment that turns it off makes `include` a render error.
    public let allowsInclude: Bool

    /// Creates an environment with the standard tags.
    ///
    /// - Parameters:
    ///   - limits: The bounds; every limit is on by default.
    ///   - syntax: How strictly to parse. ``SyntaxMode/strict`` by default, which differs from Shopify; pass
    ///     ``SyntaxMode/lax`` for Shopify's default.
    ///   - undefined: What reading a missing variable does.
    ///   - outputEscaping: Whether output is HTML-escaped. ``OutputEscaping/html`` by default, which differs from
    ///     Shopify, because the engine is built for templates that render other people's text; pass
    ///     ``OutputEscaping/none`` for Shopify's behaviour.
    ///   - filters: Filters added to the standard set; one with a standard name replaces it.
    ///   - partials: Where partials come from.
    ///   - allowsInclude: Whether templates may use `include`; `render` is always allowed.
    public init(
        limits: LiquidLimits = .default,
        syntax: SyntaxMode = .strict,
        undefined: UndefinedMode = .lenient,
        outputEscaping: OutputEscaping = .html,
        filters: [Filter] = [],
        partials: (any PartialSource)? = nil,
        allowsInclude: Bool = true
    ) {
        self.limits = limits
        self.syntax = syntax
        self.undefined = undefined
        self.outputEscaping = outputEscaping
        self.filters = Dictionary((StandardFilters.all + filters).map { ($0.name, $0) }) { _, host in host }
        self.tags = [:]
        self.partials = partials
        self.allowsInclude = allowsInclude
    }

    /// Creates an environment with the standard tags and the host's custom `tags`, which may include blocks
    /// (``LiquidBlock``), each under its own ``LiquidTag/name``.
    ///
    /// To register a type under another name, or under several, pass the tags by name to
    /// ``init(limits:syntax:undefined:outputEscaping:filters:tags:partials:allowsInclude:)-(_,_,_,_,_,[String:LiquidTag.Type],_,_)``.
    ///
    /// - Parameters:
    ///   - limits: The bounds; every limit is on by default.
    ///   - syntax: How strictly to parse; see
    ///     ``init(limits:syntax:undefined:outputEscaping:filters:partials:allowsInclude:)``.
    ///   - undefined: What reading a missing variable does.
    ///   - outputEscaping: Whether output is HTML-escaped; see
    ///     ``init(limits:syntax:undefined:outputEscaping:filters:partials:allowsInclude:)``.
    ///   - filters: Filters added to the standard set; one with a standard name replaces it.
    ///   - tags: Custom tags and blocks. Each name must be a word (letters, digits and `_`), used by one tag only, and
    ///     not the name of a standard tag or of one of their delimiters such as `else` or `endif`. A block's end tag
    ///     follows the same rules, and its clauses may reuse only the standard clauses `else`, `elsif` and `when`.
    ///   - partials: Where partials come from.
    ///   - allowsInclude: Whether templates may use `include`; `render` is always allowed.
    /// - Throws: ``LiquidError`` of kind ``LiquidError/Kind/argument`` when a tag's, end tag's or clause's name breaks
    ///   those rules.
    public init(
        limits: LiquidLimits = .default,
        syntax: SyntaxMode = .strict,
        undefined: UndefinedMode = .lenient,
        outputEscaping: OutputEscaping = .html,
        filters: [Filter] = [],
        tags: [any LiquidTag.Type],
        partials: (any PartialSource)? = nil,
        allowsInclude: Bool = true
    ) throws {
        self.init(
            limits: limits, syntax: syntax, undefined: undefined, outputEscaping: outputEscaping, filters: filters,
            partials: partials, allowsInclude: allowsInclude)
        register(try CustomTagNames.register(tags))
    }

    /// Creates an environment with the standard tags and the host's custom `tags`, each under the name it is given
    /// rather than its own ``LiquidTag/name``, so that one type can serve several names.
    ///
    /// ```swift
    /// let environment = try Environment(tags: ["shout": ShoutTag.self, "yell": ShoutTag.self])
    /// let template = try environment.parse("{% shout 'hi' %} {% yell 'there' %}")
    /// let output = try template.render()
    /// // output == "HI THERE"
    /// ```
    ///
    /// The tag reads the name it was written with in ``TagParser/name``. A block registered under several names is
    /// closed by `end` followed by the name that opened it.
    ///
    /// A dictionary literal that repeats a key traps in Swift itself, when the literal is built, before the
    /// environment sees it; a table built in code, which cannot repeat a key, does not.
    ///
    /// - Parameters:
    ///   - limits: The bounds; every limit is on by default.
    ///   - syntax: How strictly to parse; see
    ///     ``init(limits:syntax:undefined:outputEscaping:filters:partials:allowsInclude:)``.
    ///   - undefined: What reading a missing variable does.
    ///   - outputEscaping: Whether output is HTML-escaped; see
    ///     ``init(limits:syntax:undefined:outputEscaping:filters:partials:allowsInclude:)``.
    ///   - filters: Filters added to the standard set; one with a standard name replaces it.
    ///   - tags: Custom tags and blocks by the names templates write them with. Every name, and the end tag `end` +
    ///     name of every name a block is registered under, follows the rules of
    ///     ``init(limits:syntax:undefined:outputEscaping:filters:tags:partials:allowsInclude:)-(_,_,_,_,_,[LiquidTag.Type],_,_)``.
    ///   - partials: Where partials come from.
    ///   - allowsInclude: Whether templates may use `include`; `render` is always allowed.
    /// - Throws: ``LiquidError`` of kind ``LiquidError/Kind/argument`` when a name, end tag or clause breaks those
    ///   rules.
    public init(
        limits: LiquidLimits = .default,
        syntax: SyntaxMode = .strict,
        undefined: UndefinedMode = .lenient,
        outputEscaping: OutputEscaping = .html,
        filters: [Filter] = [],
        tags: [String: any LiquidTag.Type],
        partials: (any PartialSource)? = nil,
        allowsInclude: Bool = true
    ) throws {
        self.init(
            limits: limits, syntax: syntax, undefined: undefined, outputEscaping: outputEscaping, filters: filters,
            partials: partials, allowsInclude: allowsInclude)
        register(try CustomTagNames.register(named: tags))
    }

    private mutating func register(_ custom: CustomTags) {
        tags = custom.byName
        clauseNames = custom.clauseNames
        verbatimBlocks = custom.verbatimBlocks
    }

    /// Parses `source` into a ``Template``.
    ///
    /// Parsing reads the whole template, so every syntax error is found before the template is used. In
    /// ``SyntaxMode/warn`` the problems it recovered from are in the template's ``Template/warnings``.
    ///
    /// The source is checked against ``LiquidLimits/maxSourceBytes`` before any other work, and nesting against
    /// ``LiquidLimits/maxParseDepth`` before each level is entered, so parsing time and stack stay bounded whatever
    /// the source holds.
    ///
    /// - Parameters:
    ///   - source: The template text.
    ///   - name: The name used in error locations, such as a file path.
    /// - Returns: The parsed template.
    /// - Throws: ``LiquidError`` for invalid syntax, an undefined filter in ``SyntaxMode/strict``, a source larger
    ///   than ``LiquidLimits/maxSourceBytes`` or nesting deeper than ``LiquidLimits/maxParseDepth``.
    public func parse(_ source: String, name: String = "") throws -> Template {
        try parse(source, name: name, limits: limits)
    }

    /// Parses `source` within `limits` instead of the environment's, as a render parses its partials within its own.
    func parse(_ source: String, name: String, limits: LiquidLimits) throws -> Template {
        guard limits == self.limits else {
            var bounded = self
            bounded.limits = limits
            return try bounded.parse(source, name: name, limits: limits)
        }
        let byteCount = source.utf8.count
        guard byteCount <= limits.maxSourceBytes else {
            throw LiquidError(
                kind: .limitExceeded(.sourceBytes),
                message: "The template is \(byteCount) bytes; the limit is \(limits.maxSourceBytes)",
                location: nil
            )
        }
        let context = ParseContext(source: Array(source.utf8), templateName: name, environment: self)
        do {
            let nodes = try Parser(context: context).parseDocument()
            return Template(
                name: name, source: source, environment: self, nodes: nodes, warnings: context.warnings,
                omittedWarningCount: context.omittedWarningCount)
        } catch let failure as ParseFailure {
            throw context.error(failure)
        }
    }
}
