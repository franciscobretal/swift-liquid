/// One scope of a render: the variables set in it, and the loop object (`forloop` or `tablerowloop`) it holds, if
/// any.
struct Frame {
    /// The variables set in this scope, but for the loop variable of a `for` or `tablerow`.
    var variables: [ByteKey: LiquidValue] = [:]
    /// The scope's loop object: the name it is read by and the loop's position on ``RenderState/loops``.
    var loop: LoopObject?
    /// The loop variable of the `for` or `tablerow` whose scope this is. It is the only variable such a scope holds
    /// and it is set on every iteration, so it is kept out of ``variables``: setting and reading it hash nothing.
    var elementName: Name?
    /// The value of the loop variable in the iteration rendering.
    var element = LiquidValue.null

    /// The name a loop object is read by, and where its loop is.
    struct LoopObject {
        /// Whether the object is `tablerowloop` rather than `forloop`.
        let isTablerow: Bool
        /// The loop's position on ``RenderState/loops``.
        let index: Int

        /// Whether `name` reads the object. No other text is canonically equivalent to either name, which are
        /// lowercase ASCII letters, so `String`'s comparison is byte for byte here; the length is checked first, so
        /// that a long name is never normalised.
        func isNamed(_ name: String) -> Bool {
            isTablerow ? name.utf8.count == 12 && name == "tablerowloop" : name.utf8.count == 7 && name == "forloop"
        }
    }
}

extension Frame {
    /// A scope holding `variables`, such as those a custom block sets for its body.
    init(named variables: [String: LiquidValue]) {
        self.init(
            variables: Dictionary(
                variables.map { (ByteKey(text: $0.key), $0.value) }, uniquingKeysWith: { first, _ in first }))
    }

    /// The scope of a `for` or `tablerow` loop at `index` whose variable is `variable`.
    init(loopAt index: Int, isTablerow: Bool, variable: Name) {
        self.init(loop: LoopObject(isTablerow: isTablerow, index: index), elementName: variable)
    }
}
