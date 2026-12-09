/// `{% cycle group: 'a', 'b' %}`.
package struct CycleNode: Sendable {
    /// The group name, if given. Without one, cycles that list the same values share a position, as in Shopify.
    package let group: Expression?
    /// The values cycled through.
    package let values: [Expression]
    /// The offset of the tag.
    package let sourceOffset: Int
}
