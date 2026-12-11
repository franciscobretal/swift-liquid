/// A partial a custom node renders, as it told analysis in ``NodeAnalysis/renderPartial(named:arguments:variables:)``.
struct CustomPartial: Sendable {
    /// The partial's name, or `nil` when the node computes it when rendering.
    let name: String?
    /// The arguments whose values are expressions of the node, as a reference lists them.
    let arguments: [PartialReference.Argument]
    /// Every name the partial's isolated scope starts with.
    let names: Set<String>
    /// The offset of the node's tag.
    let offset: Int
}
