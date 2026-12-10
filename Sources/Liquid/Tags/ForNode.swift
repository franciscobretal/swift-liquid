/// `{% for variable in collection %}…{% else %}…{% endfor %}`.
package struct ForNode: Sendable {
    /// The loop variable.
    package let variable: String
    /// What is iterated: a path or a range.
    package let collection: Expression
    /// `limit:`, if given.
    package let limit: Expression?
    /// `offset:`, if given.
    package let offset: ForOffset?
    /// Whether `reversed` was given.
    package let reversed: Bool
    /// The loop body.
    package let body: [Node]
    /// What renders when the collection is empty, if anything.
    package let elseBody: [Node]?
    /// The offset of the last `else` tag, whose body ``elseBody`` is; the tag's own offset when there is none.
    package let elseOffset: Int
    /// The key `offset: continue` remembers its position under: the variable and the collection as written.
    package let continueKey: String
    /// The offset of the tag.
    package let sourceOffset: Int
}
