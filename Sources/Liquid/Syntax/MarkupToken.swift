/// A `{{ … }}` or `{% … %}` token as Shopify's tokenizer delimits it, used to read bodies that are not parsed.
struct MarkupToken {
    /// The offset of the token's `{{` or `{%`.
    let start: Int
    /// The offset just after the token.
    let end: Int
    /// Whether the token opens with `{%`.
    let opensWithTag: Bool
    /// Whether the token ends with `%}`: every `{%` token does, and so does a `{{` token that met a `{%` before
    /// its `}` or was cut at a `}` right after a `%`.
    let endsWithTagEnd: Bool
}
