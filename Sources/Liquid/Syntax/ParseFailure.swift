/// A problem found while parsing, located by byte offset.
///
/// It becomes a ``LiquidError`` with a line and column only when it reaches the host, so recovering from one in lax
/// mode, or keeping it as a warning that is later dropped, costs no location lookup.
struct ParseFailure: Error {
    let kind: LiquidError.Kind
    let message: String
    let offset: Int

    static func syntax(_ message: String, at offset: Int) -> ParseFailure {
        ParseFailure(kind: .syntax, message: message, offset: offset)
    }
}
