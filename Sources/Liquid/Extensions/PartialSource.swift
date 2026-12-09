/// Where `render` and `include` find the partials they name.
///
/// The renderer, which is not built yet, asks the environment's source for each partial a template renders.
///
/// A source is synchronous: the host loads what partials may be needed before it renders. The engine keeps no cache;
/// a source that wants one caches parsed templates itself.
public protocol PartialSource: Sendable {
    /// The partial called `name`, or `nil` when there is none.
    ///
    /// - Parameter name: The name as written in the template, such as `"product"`.
    /// - Returns: The partial's source or parsed template, or `nil`.
    /// - Throws: Any error the host wants the render to fail with.
    func partial(named name: String) throws -> PartialContent?
}
