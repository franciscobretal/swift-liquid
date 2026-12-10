extension LiquidJSONError {
    /// The category of a ``LiquidJSONError``.
    ///
    /// New cases may be added in 0.x releases: a `switch` over this enum outside the library needs a `default` branch.
    public enum Kind: Sendable, Hashable, CustomStringConvertible {
        /// The document is not JSON as RFC 8259 defines it: a missing or unexpected character, a trailing comma, a
        /// leading zero, an invalid escape, a lone surrogate, an unescaped control character, or content after the
        /// value.
        case syntax
        /// The document's bytes are not valid UTF-8.
        case invalidUTF8
        /// A number is too large in magnitude for a `Double`, such as `1e400`.
        case numberOutOfRange
        /// Arrays and objects nest deeper than the reader's `maxDepth`.
        case depthExceeded

        /// A short name for the kind.
        public var description: String {
            switch self {
            case .syntax: "syntax"
            case .invalidUTF8: "UTF-8"
            case .numberOutOfRange: "number"
            case .depthExceeded: "depth"
            }
        }
    }
}
