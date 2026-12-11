/// Where a render lives while a custom node runs.
///
/// The renderer is a value that its functions pass along `inout`. A custom node's ``RenderContext`` cannot hold such
/// a reference, so for as long as the node renders the renderer is moved here, where the context reaches it, and it
/// is moved back when the node returns. What stays behind meanwhile, and what waits here between two custom nodes,
/// is a hollow renderer with one empty scope and no output. A body the node renders runs on the renderer where it is,
/// here; a custom node inside that body moves it on to a host of its own.
final class RenderHost {
    var renderer: Renderer

    init(_ renderer: Renderer) {
        self.renderer = renderer
    }
}
