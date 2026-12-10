/// The HTML escapes output uses under ``OutputEscaping/html``: the five characters `CGI.escapeHTML` escapes, as
/// Shopify's `escape` filter does.
enum HTMLEscaping {
    /// What `byte` is written as, or an empty string when it is written as itself.
    static func replacement(for byte: UInt8) -> String {
        switch byte {
        case ASCII.ampersand: "&amp;"
        case ASCII.lessThan: "&lt;"
        case ASCII.greaterThan: "&gt;"
        case ASCII.doubleQuote: "&quot;"
        case ASCII.singleQuote: "&#39;"
        default: ""
        }
    }

    /// The UTF-8 bytes `byte` takes once escaped.
    static func escapedLength(of byte: UInt8) -> Int {
        switch byte {
        case ASCII.ampersand, ASCII.singleQuote: 5
        case ASCII.lessThan, ASCII.greaterThan: 4
        case ASCII.doubleQuote: 6
        default: 1
        }
    }
}
