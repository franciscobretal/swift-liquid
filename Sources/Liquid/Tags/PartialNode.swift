/// `{% render %}` or `{% include %}`.
package struct PartialNode: Sendable {
    /// The partial's name.
    package let name: PartialName
    /// `with value` or `for collection`, if given.
    package let binding: PartialBinding?
    /// `as name`, if given.
    package let alias: String?
    /// The keyword arguments, in the order written.
    package let arguments: [KeywordArgument]
    /// The offset of the tag.
    package let sourceOffset: Int
}
