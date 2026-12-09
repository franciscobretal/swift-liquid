/// A `name: value` argument of a filter, `render` or `include`.
package struct KeywordArgument: Sendable, Hashable {
    /// The argument's name.
    package let name: String
    /// The argument's value.
    package let value: Expression
}
