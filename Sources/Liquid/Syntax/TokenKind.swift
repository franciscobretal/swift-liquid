/// What a ``Token`` is. Ranges are byte offsets into the source.
enum TokenKind {
    /// Literal text, already trimmed by whitespace control.
    case text(Range<Int>)
    /// `{{ markup }}`.
    case output(Range<Int>)
    /// `{% name markup %}`.
    case tag(name: Range<Int>, markup: Range<Int>)
    /// `{% raw %}body{% endraw %}` or `{% doc %}body{% enddoc %}`, with the opening tag's markup, which must be
    /// empty.
    case verbatim(VerbatimTag, body: Range<Int>, markup: Range<Int>)
    /// A custom block whose body is kept as written, `{% name markup %}body{% endname %}`: its position in the
    /// environment's ``VerbatimBlockTable``, which gives its name and type, and its markup. The position is 32 bits
    /// so that tokens stay as small, and as cheap to copy, as without this case.
    case verbatimBlock(Int32, markup: Range<Int>, body: Range<Int>)
    /// A whole `{% comment %}…{% endcomment %}` block, or a `comment` block inside `{% liquid %}`.
    case comment
    /// The start of a `{% liquid %}` tag, whose lines follow as tags.
    case liquidStart
    /// The end of a `{% liquid %}` tag.
    case liquidEnd
}
