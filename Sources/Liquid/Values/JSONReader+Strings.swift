extension JSONReader {
    /// Reads a string from its opening quote to past its closing one.
    ///
    /// A string without escapes is built straight from the document's bytes; one with escapes is gathered into a
    /// byte buffer first. Either way the `String` is built once, from bytes already checked to be UTF-8.
    mutating func readString() throws(LiquidJSONError) -> String {
        position += 1
        let start = position
        try skipPlainText()
        if bytes[position] == ASCII.doubleQuote {
            position += 1
            return String(decoding: bytes[start..<(position - 1)], as: UTF8.self)
        }
        var buffer = Array(bytes[start..<position])
        while bytes[position] == ASCII.backslash {
            try appendEscape(to: &buffer)
            let runStart = position
            try skipPlainText()
            buffer.append(contentsOf: bytes[runStart..<position])
        }
        position += 1
        return String(decoding: buffer, as: UTF8.self)
    }

    /// Moves past text that needs no unescaping, up to the next quote or backslash, checking it is UTF-8 without
    /// control characters. On return, `position` is on that quote or backslash.
    private mutating func skipPlainText() throws(LiquidJSONError) {
        while let byte = peek() {
            switch byte {
            case ASCII.doubleQuote, ASCII.backslash: return
            case 0..<0x20:
                throw error(.syntax, "Control character U+\(Self.hex(byte, width: 4)) must be escaped in a string")
            case 0x20..<0x80: position += 1
            default: try skipMultibyteSequence(lead: byte)
            }
        }
        throw error(.syntax, "Expected '\"' to close the string, but the document ended")
    }

    /// Moves past one multibyte UTF-8 sequence, rejecting overlong forms, surrogates and scalars above U+10FFFF.
    private mutating func skipMultibyteSequence(lead: UInt8) throws(LiquidJSONError) {
        guard let (length, second) = Self.sequenceShape(lead: lead) else {
            throw error(.invalidUTF8, "Invalid UTF-8 lead byte 0x\(Self.hex(lead, width: 2))")
        }
        for offset in 1..<length {
            let expected = offset == 1 ? second : 0x80...0xBF
            guard position + offset < bytes.count, expected.contains(bytes[position + offset]) else {
                throw error(.invalidUTF8, "Invalid UTF-8 sequence", at: position + offset)
            }
        }
        position += length
    }

    /// The length of the sequence a lead byte starts, and the range its second byte must fall in (RFC 3629).
    private static func sequenceShape(lead: UInt8) -> (Int, ClosedRange<UInt8>)? {
        switch lead {
        case 0xC2...0xDF: (2, 0x80...0xBF)
        case 0xE0: (3, 0xA0...0xBF)
        case 0xED: (3, 0x80...0x9F)
        case 0xE1...0xEF: (3, 0x80...0xBF)
        case 0xF0: (4, 0x90...0xBF)
        case 0xF1...0xF3: (4, 0x80...0xBF)
        case 0xF4: (4, 0x80...0x8F)
        default: nil
        }
    }

    private mutating func appendEscape(to buffer: inout [UInt8]) throws(LiquidJSONError) {
        let start = position
        position += 1
        guard let marker = peek() else {
            throw error(.syntax, "Expected an escape after '\\', but the document ended")
        }
        position += 1
        switch marker {
        case ASCII.doubleQuote, ASCII.backslash, ASCII.slash: buffer.append(marker)
        case UInt8(ascii: "b"): buffer.append(0x08)
        case UInt8(ascii: "f"): buffer.append(0x0C)
        case UInt8(ascii: "n"): buffer.append(ASCII.newline)
        case UInt8(ascii: "r"): buffer.append(ASCII.carriageReturn)
        case UInt8(ascii: "t"): buffer.append(ASCII.tab)
        case UInt8(ascii: "u"): UTF8.encode(try readUnicodeEscape(from: start)) { buffer.append($0) }
        default: throw error(.syntax, "Invalid escape \(Self.describeEscape(marker)) in a string", at: start)
        }
    }

    /// An escape as an error message shows it: `'\x'`, or the byte after the backslash when it is not printable.
    private static func describeEscape(_ marker: UInt8) -> String {
        guard marker > ASCII.space, marker < 0x7F else {
            return "'\\' followed by \(describe(marker))"
        }
        return "'\\\(Character(Unicode.Scalar(marker)))'"
    }

    /// Reads the four hexadecimal digits after `\u`, and the low surrogate's `\uXXXX` after a high one.
    private mutating func readUnicodeEscape(from start: Int) throws(LiquidJSONError) -> Unicode.Scalar {
        let first = try readHex4()
        if let scalar = Unicode.Scalar(first) {
            return scalar
        }
        guard first < 0xDC00 else {
            throw error(.syntax, "Lone low surrogate \\u\(Self.hex(first, width: 4)) in a string", at: start)
        }
        guard peek() == ASCII.backslash, position + 1 < bytes.count, bytes[position + 1] == UInt8(ascii: "u") else {
            throw error(
                .syntax, "High surrogate \\u\(Self.hex(first, width: 4)) is not followed by a low surrogate", at: start)
        }
        position += 2
        let second = try readHex4()
        guard (0xDC00...0xDFFF).contains(second),
            let scalar = Unicode.Scalar(0x10000 + ((first - 0xD800) << 10) + (second - 0xDC00))
        else {
            throw error(
                .syntax, "High surrogate \\u\(Self.hex(first, width: 4)) is not followed by a low surrogate", at: start)
        }
        return scalar
    }

    private mutating func readHex4() throws(LiquidJSONError) -> UInt32 {
        var value: UInt32 = 0
        for _ in 0..<4 {
            guard let byte = peek(), let digit = Self.hexValue(byte) else {
                throw unexpected("Expected four hexadecimal digits after '\\u'")
            }
            value = value << 4 | digit
            position += 1
        }
        return value
    }

    private static func hexValue(_ byte: UInt8) -> UInt32? {
        switch byte {
        case ASCII.zero...UInt8(ascii: "9"): UInt32(byte - ASCII.zero)
        case UInt8(ascii: "a")...UInt8(ascii: "f"): UInt32(byte - UInt8(ascii: "a") + 10)
        case UInt8(ascii: "A")...UInt8(ascii: "F"): UInt32(byte - UInt8(ascii: "A") + 10)
        default: nil
        }
    }

    /// `value` in uppercase hexadecimal, padded with zeros to `width` digits.
    static func hex(_ value: some BinaryInteger, width: Int) -> String {
        let digits = String(value, radix: 16, uppercase: true)
        return String(repeating: "0", count: max(0, width - digits.count)) + digits
    }
}
