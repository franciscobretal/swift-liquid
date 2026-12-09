/// `{% cycle group: 'a', 'b' %}`.
package struct CycleNode: Sendable {
    /// The group name, if given.
    package let group: Expression?
    /// The values cycled through.
    package let values: [Expression]
    /// Without a group, the key that cycles listing the same literal values share a position under, as in Shopify,
    /// where the key is the text of the parsed values: their Ruby inspection, such as `["a", "b"]`. `nil` when a
    /// value is not a literal, which makes the tag's position its own, as Shopify's key then names the objects
    /// parsed for this tag.
    package let literalKey: String?
    /// The offset of the tag.
    package let sourceOffset: Int
}
