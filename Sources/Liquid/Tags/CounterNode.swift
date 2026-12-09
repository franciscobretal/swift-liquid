/// `{% increment name %}` or `{% decrement name %}`.
package struct CounterNode: Sendable {
    /// The counter's name.
    package let name: String
    /// The offset of the tag.
    package let sourceOffset: Int
}
