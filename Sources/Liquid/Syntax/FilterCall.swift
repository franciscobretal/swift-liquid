/// One filter in a chain, with its arguments: `| name: positional, key: value`.
package struct FilterCall: Sendable {
    /// The filter, resolved from the environment when the template was parsed.
    package let filter: Filter
    /// The positional arguments, in order.
    package let positional: [Expression]
    /// The keyword arguments, in the order they were written.
    package let keyword: [KeywordArgument]
    /// The offset of the filter's name.
    package let sourceOffset: Int
}
