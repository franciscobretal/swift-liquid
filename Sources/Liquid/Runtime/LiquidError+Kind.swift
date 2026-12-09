extension LiquidError {
    /// The category of a ``LiquidError``.
    ///
    /// New cases may be added in 0.x releases: a `switch` over this enum outside the library needs a `default` branch.
    public enum Kind: Sendable, Hashable, CustomStringConvertible {
        /// The template is not valid Liquid.
        case syntax
        /// Rendering failed, for example on an integer overflow.
        case render
        /// A limit was breached.
        case limitExceeded(LimitKind)
        /// A variable was read that does not exist, in ``UndefinedMode/strict``.
        case undefinedVariable
        /// A filter was used that the environment does not define.
        case undefinedFilter
        /// A tag or filter received an argument it cannot use.
        case argument

        /// A short name for the kind.
        public var description: String {
            switch self {
            case .syntax: "syntax"
            case .render: "render"
            case .limitExceeded(let limit): "limit (\(limit.rawValue))"
            case .undefinedVariable: "undefined variable"
            case .undefinedFilter: "undefined filter"
            case .argument: "argument"
            }
        }
    }
}
