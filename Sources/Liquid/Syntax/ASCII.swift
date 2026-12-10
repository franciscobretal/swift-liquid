/// The bytes the lexers and parsers compare against.
enum ASCII {
    static let tab = UInt8(ascii: "\t")
    static let newline = UInt8(ascii: "\n")
    static let carriageReturn = UInt8(ascii: "\r")
    static let space = UInt8(ascii: " ")
    static let bang = UInt8(ascii: "!")
    static let doubleQuote = UInt8(ascii: "\"")
    static let hash = UInt8(ascii: "#")
    static let percent = UInt8(ascii: "%")
    static let ampersand = UInt8(ascii: "&")
    static let singleQuote = UInt8(ascii: "'")
    static let openRound = UInt8(ascii: "(")
    static let closeRound = UInt8(ascii: ")")
    static let plus = UInt8(ascii: "+")
    static let comma = UInt8(ascii: ",")
    static let dash = UInt8(ascii: "-")
    static let dot = UInt8(ascii: ".")
    static let slash = UInt8(ascii: "/")
    static let colon = UInt8(ascii: ":")
    static let lessThan = UInt8(ascii: "<")
    static let equals = UInt8(ascii: "=")
    static let greaterThan = UInt8(ascii: ">")
    static let question = UInt8(ascii: "?")
    static let openSquare = UInt8(ascii: "[")
    static let backslash = UInt8(ascii: "\\")
    static let closeSquare = UInt8(ascii: "]")
    static let underscore = UInt8(ascii: "_")
    static let openBrace = UInt8(ascii: "{")
    static let pipe = UInt8(ascii: "|")
    static let closeBrace = UInt8(ascii: "}")
    static let zero = UInt8(ascii: "0")

    /// Ruby's `\s`: space, tab, newline, vertical tab, form feed and carriage return.
    static func isWhitespace(_ byte: UInt8) -> Bool {
        byte == space || (byte >= tab && byte <= carriageReturn)
    }

    static func isDigit(_ byte: UInt8) -> Bool {
        byte >= zero && byte <= UInt8(ascii: "9")
    }

    static func isLetter(_ byte: UInt8) -> Bool {
        (byte >= UInt8(ascii: "a") && byte <= UInt8(ascii: "z"))
            || (byte >= UInt8(ascii: "A") && byte <= UInt8(ascii: "Z"))
    }

    static func isLowercase(_ byte: UInt8) -> Bool {
        byte >= UInt8(ascii: "a") && byte <= UInt8(ascii: "z")
    }

    /// Ruby's `\w`: letters, digits and underscore.
    static func isWord(_ byte: UInt8) -> Bool {
        isLetter(byte) || isDigit(byte) || byte == underscore
    }

    static func isIdentifierStart(_ byte: UInt8) -> Bool {
        isLetter(byte) || byte == underscore
    }

    static func isQuote(_ byte: UInt8) -> Bool {
        byte == doubleQuote || byte == singleQuote
    }

    /// `byte` with an ASCII capital letter lowered.
    static func lowercased(_ byte: UInt8) -> UInt8 {
        byte >= UInt8(ascii: "A") && byte <= UInt8(ascii: "Z") ? byte | 0x20 : byte
    }

    /// `byte` with an ASCII small letter raised.
    static func uppercased(_ byte: UInt8) -> UInt8 {
        isLowercase(byte) ? byte & 0xDF : byte
    }

    /// The value of a hexadecimal digit in either case, or `nil`.
    static func hexDigitValue(_ byte: UInt8) -> Int? {
        if isDigit(byte) {
            return Int(byte - zero)
        }
        let lowered = lowercased(byte)
        guard lowered >= UInt8(ascii: "a"), lowered <= UInt8(ascii: "f") else {
            return nil
        }
        return Int(lowered - UInt8(ascii: "a")) + 10
    }

    /// A UTF-8 continuation byte, which does not start a new scalar.
    static func isContinuation(_ byte: UInt8) -> Bool {
        byte & 0xC0 == 0x80
    }
}
