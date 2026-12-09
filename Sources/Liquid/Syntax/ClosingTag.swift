/// Where the tag that closes a verbatim body (`endraw`, `enddoc`) was found.
struct ClosingTag {
    /// The offset of the `{%` that names the end tag.
    let start: Int
    /// The offset just after the token's `%}`.
    let end: Int
    /// Whether the token ends with `-%}`, which trims the text after it.
    let trimsRight: Bool
}
