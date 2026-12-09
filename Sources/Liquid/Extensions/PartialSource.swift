/// Where `render` and `include` find the partials they name.
///
/// A render asks the environment's source for a partial each time a `render` or `include` tag runs, by the name the
/// tag gives:
///
/// ```swift
/// struct Snippets: PartialSource {
///     let sources: [String: String]
///
///     func partial(named name: String) throws -> PartialContent? {
///         sources[name].map(PartialContent.source)
///     }
/// }
///
/// let environment = Environment(partials: Snippets(sources: ["price": "{{ amount }} {{ currency }}"]))
/// let template = try environment.parse("{% render 'price', amount: 12, currency: 'EUR' %}")
/// // try template.render() == "12 EUR"
/// ```
///
/// A source is synchronous: the host loads what partials may be needed before it renders. The engine keeps no cache;
/// a source that wants one caches parsed templates itself and returns them as ``PartialContent/template(_:)``, which
/// saves parsing the partial on every render. <doc:Partials> has the details.
public protocol PartialSource: Sendable {
    /// The partial called `name`, or `nil` when there is none.
    ///
    /// - Parameter name: The name as written in the template, such as `"product"`.
    /// - Returns: The partial's source or parsed template, or `nil`.
    /// - Throws: Any error the host wants the render to fail with.
    func partial(named name: String) throws -> PartialContent?
}
