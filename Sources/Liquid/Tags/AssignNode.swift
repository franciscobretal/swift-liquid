/// `{% assign name = value %}`.
package struct AssignNode: Sendable {
    /// The variable assigned, exactly as written (it may contain `.` or `[`, as in Shopify).
    package let name: String
    /// The value assigned.
    package let value: FilteredExpression
    /// The offset of the tag.
    package let sourceOffset: Int
}
