/// One scope of a render: the variables set in it, and the loop object (`forloop` or `tablerowloop`) it holds, if
/// any.
struct Frame {
    /// The variables set in this scope.
    var variables: [ByteKey: LiquidValue] = [:]
    /// The name the scope's loop object is read by, and the loop's position on ``RenderState/loops``.
    var loop: (name: String, index: Int)?
}

extension Frame {
    /// A scope holding `variables`, such as those a custom block sets for its body.
    init(named variables: [String: LiquidValue]) {
        self.init(
            variables: Dictionary(
                variables.map { (ByteKey(text: $0.key), $0.value) }, uniquingKeysWith: { first, _ in first }))
    }
}
