/// Where a `{{` token ends, as Shopify's tokenizer reads it.
struct VariableTokenEnd {
    /// The offset just after the token.
    let end: Int
    /// Whether the token ends with `}}`, the only ending that makes it an output.
    let closesOutput: Bool
    /// Whether a `{%` came before any `}`, which turns the token into a tag token ending at the next `%}`.
    let becameTag: Bool
}
