/// A tag token as the parser sees it: its name, markup, offset and, when known, its keyword.
struct TagHead {
    let name: Range<Int>
    let markup: Range<Int>
    /// The offset of the tag's `{%`, or of its name on a `{% liquid %}` line.
    let offset: Int
    let keyword: TagKeyword?
}
