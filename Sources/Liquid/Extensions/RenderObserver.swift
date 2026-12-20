/// Watches one render enter and leave its partials, for a host that times or traces them.
///
/// Pass an observer in ``RenderOptions/observer``. The render calls ``willRenderPartial(named:)`` each time it
/// enters a partial, whether `render`, `include` or ``RenderContext/renderPartial(named:with:)`` entered it, and
/// ``didRenderPartial(named:)`` each time it leaves one, so the calls nest as the partials do. `InMemoryPartials` is
/// the source shown in ``PartialSource``:
///
/// ```swift
/// final class PartialLog: RenderObserver, @unchecked Sendable {
///     private(set) var events: [String] = []
///
///     func willRenderPartial(named name: String) {
///         events.append("enter \(name)")
///     }
///
///     func didRenderPartial(named name: String) {
///         events.append("leave \(name)")
///     }
/// }
///
/// let environment = Environment(partials: InMemoryPartials(sources: ["card": "<li>card</li>"]))
/// let log = PartialLog()
/// let template = try environment.parse("{% render 'card' %}{% render 'card' %}", name: "page")
/// _ = try template.render([:], options: RenderOptions(observer: log))
/// // log.events == ["enter card", "leave card", "enter card", "leave card"]
/// ```
///
/// A partial rendered once per element with `render … for` is entered and left once per element. A partial that
/// throws, or that a limit or the deadline ends, is still left, as the error unwinds through each partial it is
/// in, so every ``willRenderPartial(named:)`` has its ``didRenderPartial(named:)``. A partial that cannot be found,
/// or that a limit keeps from being entered, is neither.
///
/// The calls are made on the task that renders, one at a time and in order, and the render waits for each to
/// return: keep them short. An observer used by one render at a time needs no lock, which is why a class that
/// records into its own storage can be `@unchecked Sendable`; one shared by renders that run at once must
/// synchronise itself.
public protocol RenderObserver: Sendable {
    /// The render is entering a partial, before the partial's first node renders.
    ///
    /// - Parameter name: The name of the partial's template, ``Template/name``: the name the template asked for,
    ///   unless the ``PartialSource`` returned a template parsed under another name.
    func willRenderPartial(named name: String)

    /// The render is leaving the partial it last entered, whether the partial finished or threw.
    ///
    /// - Parameter name: The same name ``willRenderPartial(named:)`` was given.
    func didRenderPartial(named name: String)
}
