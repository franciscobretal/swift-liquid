/// What an expression in a template is, without the syntax tree: its kind, its filters and the variables it reads.
///
/// ```swift
/// let template = try Environment().parse("{% render 'price', amount: product.price, currency: 'EUR' %}")
/// let arguments = template.analyze().partials[0].arguments
/// // arguments.map(\.name) == ["amount", "currency"]
/// // arguments[0].value.kind == .variable(VariableLookup([.key("product"), .key("price")]))
/// // arguments[1].value.kind == .literal("EUR")
/// ```
public struct ExpressionSummary: Sendable, Hashable {
    /// What the expression is before its filters apply.
    public let kind: Kind
    /// The names of the filters applied to it, in order.
    public let filters: [String]
    /// Every variable the expression reads, including those in ranges, computed keys, conditions and filter
    /// arguments: each lookup in the order written, followed by the variables of its computed keys.
    ///
    /// Whether one is a global where the expression is evaluated is in the ``TemplateAnalysis/variables`` entry for
    /// the same lookup at the tag's location.
    public let variables: [VariableLookup]
}
