/// One unit of a template's source, as the lexer splits it.
struct Token {
    var kind: TokenKind
    /// The offset where the token starts in the source.
    let offset: Int
}
