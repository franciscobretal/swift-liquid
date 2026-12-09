/// `{% tablerow variable in collection %}…{% endtablerow %}`.
package struct TablerowNode: Sendable {
    /// The loop variable.
    package let variable: String
    /// What is iterated.
    package let collection: Expression
    /// `cols:`, if given.
    package let columns: Expression?
    /// `limit:`, if given.
    package let limit: Expression?
    /// `offset:`, if given.
    package let offset: Expression?
    /// The cell body.
    package let body: [Node]
    /// The offset of the tag.
    package let sourceOffset: Int
}
