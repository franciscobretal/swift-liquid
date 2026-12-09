/// The evaluated arguments of one filter call: `| name: positional, key: keyword`.
public struct FilterArguments: Sendable {
    /// The positional arguments, in order.
    public let positional: [LiquidValue]
    /// The keyword arguments, in the order they were written.
    public let keyword: LiquidObject

    /// Creates arguments.
    ///
    /// - Parameters:
    ///   - positional: The positional arguments, in order.
    ///   - keyword: The keyword arguments, in the order they were written.
    public init(positional: [LiquidValue] = [], keyword: LiquidObject = LiquidObject()) {
        self.positional = positional
        self.keyword = keyword
    }
}
