/// A clause of a custom block, such as `{% else %}`: its name and where its tag is.
package struct CustomClause: Sendable {
    /// The clause's name.
    package let name: String
    /// The offset of the clause's tag.
    package let sourceOffset: Int
}
