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

    /// The UTF-8 bytes `bytes` take once escaped.
    static func escapedLength(of bytes: [UInt8]) -> Int {
        var extra = 0
        for byte in bytes where needsEscaping(byte) {
            extra += escapedLength(of: byte) - 1
        }
        // Each byte adds at most five, and an array holds fewer than `Int.max / 8` bytes.
        return bytes.count + extra
    }

    /// `bytes` escaped, as text; `length` is their ``escapedLength(of:)-(Array<UInt8>)``.
    static func escaped(_ bytes: [UInt8], length: Int) -> String {
        var escaped: [UInt8] = []
        escaped.reserveCapacity(length)
        for byte in bytes {
            guard needsEscaping(byte) else {
                escaped.append(byte)
                continue
            }
            escaped.append(contentsOf: replacement(for: byte).utf8)
        }
        return String(decoding: escaped, as: UTF8.self)
    }

    /// Whether `byte` is one of the five escaped. All five are below `@`, so one comparison rules out letters and
    /// every byte of a longer UTF-8 sequence.
    private static func needsEscaping(_ byte: UInt8) -> Bool {
        byte < 0x40 && escapedLength(of: byte) != 1
    }
}
