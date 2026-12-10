/// One scope of a render: the variables set in it, and the loop object (`forloop` or `tablerowloop`) it holds, if
/// any.
struct Frame {
    /// The variables set in this scope.
    var variables: [String: LiquidValue] = [:]
    /// The name the scope's loop object is read by, and the loop's position on ``RenderState/loops``.
    var loop: (name: String, index: Int)?
}
