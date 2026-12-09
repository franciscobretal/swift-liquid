/// `{% capture name %}…{% endcapture %}`.
package struct CaptureNode: Sendable {
    /// The variable the rendered body is assigned to.
    package let name: String
    /// The body.
    package let body: [Node]
    /// The offset of the tag.
    package let sourceOffset: Int
}
