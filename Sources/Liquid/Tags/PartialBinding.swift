/// How a partial receives a value under its own name.
package enum PartialBinding: Sendable, Hashable {
    /// `with value`: the partial renders once with the value.
    case with(Expression)
    /// `for collection`: the partial renders once per element.
    case `for`(Expression)
}
