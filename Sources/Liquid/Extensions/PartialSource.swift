/// Where `render` and `include` find the partials they name.
///
/// A render asks the environment's source for a partial the first time a `render` or `include` tag names it, and
/// reuses the answer for the rest of that render:
///
/// ```swift
/// struct InMemoryPartials: PartialSource {
///     let sources: [String: String]
///
///     func partial(named name: String) throws -> PartialContent? {
///         sources[name].map(PartialContent.source)
///     }
/// }
///
/// let environment = Environment(partials: InMemoryPartials(sources: ["price": "{{ amount }} {{ currency }}"]))
/// let template = try environment.parse("{% render 'price', amount: 12, currency: 'EUR' %}")
/// // try template.render() == "12 EUR"
/// ```
///
/// A source is synchronous: the host loads what partials may be needed before it renders. The engine keeps nothing
/// between renders; a source that wants a cache keeps parsed templates itself and returns them as
/// ``PartialContent/template(_:)``, which saves parsing the partial on every render.
///
/// The name is passed exactly as the template gives it, without validation. A source that reads files must reject a
/// name that would leave its directory, such as `../private` or an absolute path. <doc:Partials> has the details.
public protocol PartialSource: Sendable {
    /// The partial called `name`, or `nil` when there is none.
    ///
    /// - Parameter name: The name as written in the template, such as `"product"`, unvalidated.
    /// - Returns: The partial's source or parsed template, or `nil`.
    /// - Throws: Any error the host wants the render to fail with.
    func partial(named name: String) throws -> PartialContent?
}
