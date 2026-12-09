/// An output, `{{ … }}`, or an `echo` tag.
package struct OutputNode: Sendable {
    /// What is written.
    package let value: FilteredExpression
    /// The offset of the output or tag.
    package let sourceOffset: Int
}
