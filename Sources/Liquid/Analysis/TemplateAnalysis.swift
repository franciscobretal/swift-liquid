/// What a template reads and uses, found without rendering it: its variables, filters, tags and partials.
///
/// Make one with ``Template/analyze(followingPartials:)``:
///
/// ```swift
/// let source =
///     "{% assign title = article.title | upcase %}<h1>{{ title }}</h1>"
///     + "{% render 'byline', author: article.author %}"
/// let template = try Environment().parse(source)
/// let analysis = template.analyze()
/// let globals = analysis.globals.map(\.lookup.description)
/// // globals == ["article.title", "article.author"]
/// let locals = analysis.locals.map(\.lookup.description)
/// // locals == ["title"]
/// let filters = analysis.filters.map(\.name)
/// // filters == ["upcase"]
/// let partials = analysis.partials.map(\.name)
/// // partials == ["byline"]
/// ```
///
/// Every list is in the order the template reaches its entries, partials' entries where the partial is reached.
/// An entry appears once however often a followed partial is reached. <doc:Analysis> explains the scoping rules.
public struct TemplateAnalysis: Sendable, Hashable {
    /// Every variable the template reads, global or not, in source order.
    public let variables: [VariableReference]
    /// Every filter the template applies.
    public let filters: [FilterReference]
    /// Every tag the template uses, standard and custom.
    public let tags: [TagReference]
    /// Every `render` and `include` tag, up to the first 10,000; ``omittedPartialCount`` counts the rest.
    public let partials: [PartialReference]
    /// The partials analysis could not follow, up to the first 100, and last, beyond those 100, where it stopped if
    /// it ran past ``LiquidLimits/maxRenderDuration`` (``AnalysisProblem/Kind/stopped(_:)``);
    /// ``omittedProblemCount`` counts the rest. When partials are not followed, empty unless analysis stopped.
    public let problems: [AnalysisProblem]
    /// The `render` and `include` tags found past the first 10,000, which ``partials`` does not list, so that
    /// following partials that name many others cannot make the result grow without bound. A tag reached again is
    /// counted again.
    public let omittedPartialCount: Int
    /// The problems found past the first 100, which ``problems`` does not list. A problem found again is counted
    /// again.
    public let omittedProblemCount: Int

    /// The variables read from the globals the host passes to ``Template/render(_:)``.
    public var globals: [VariableReference] {
        variables.filter(\.isGlobal)
    }

    /// The variables read after the template set them itself.
    public var locals: [VariableReference] {
        variables.filter { !$0.isGlobal }
    }
}
