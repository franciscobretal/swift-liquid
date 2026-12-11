/// The filters that encode and decode URL components.
enum URLFilters {
    static let all: [Filter] = [urlEncode, urlDecode]

    static let urlEncode = FilterBuilder.make("url_encode") { input, run in
        guard input != .null else {
            return .null
        }
        return .string(try encoded(run.text(input), run))
    }

    /// `text` as Ruby's `CGI.escape` writes it: letters, digits and `_.-~` as they are, a space as `+`, any other
    /// byte as `%XX`. The length is counted first and checked once; text that needs no change is returned as it is.
    /// Encoded text is never shorter than the text, so text that does not fit as it is, is refused before its bytes
    /// are copied: a copy of the bytes is read much faster than the string a byte at a time, but short text is not
    /// worth the allocation.
    private static func encoded(_ text: String, _ run: FilterRun) throws -> String {
        try run.check(bytes: text.utf8.count)
        guard text.utf8.count > TextScanning.shortText else {
            return try encoded(text.utf8, of: text, run)
        }
        return try encoded(Array(text.utf8), of: text, run)
    }

    /// `text`, whose bytes are `source`, encoded.
    private static func encoded<Bytes: Collection<UInt8>>(_ source: Bytes, of text: String, _ run: FilterRun) throws
        -> String
    {
        let percentEncoded = source.count { !isKept($0) && $0 != 0x20 }
        let (extra, overflow) = percentEncoded.multipliedReportingOverflow(by: 2)
        let (length, sumOverflow) = source.count.addingReportingOverflow(extra)
        guard !overflow, !sumOverflow else {
            throw FilterError.assignBytes(run.name, limit: run.limit)
        }
        try run.check(bytes: length)
        guard length != source.count || source.contains(0x20) else {
            return text
        }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(length)
        for byte in source {
            appendEncoded(byte, to: &bytes)
        }
        return TextScanning.text(bytes)
    }

    private static func isKept(_ byte: UInt8) -> Bool {
        ASCII.isLetter(byte) || ASCII.isDigit(byte) || byte == UInt8(ascii: "_") || byte == UInt8(ascii: ".")
            || byte == UInt8(ascii: "-") || byte == UInt8(ascii: "~")
    }

    private static let hexDigits = Array("0123456789ABCDEF".utf8)

    static let urlDecode = FilterBuilder.make("url_decode") { input, run in
        guard input != .null else {
            return .null
        }
        let decoded = percentDecoded(Array(try run.text(input).utf8))
        guard UTF8Text.isValid(decoded) else {
            throw FilterError.argument("invalid byte sequence in UTF-8")
        }
        try run.check(bytes: decoded.count)
        return .string(TextScanning.text(decoded))
    }

    private static func appendEncoded(_ byte: UInt8, to bytes: inout [UInt8]) {
        if isKept(byte) {
            bytes.append(byte)
        } else if byte == 0x20 {
            bytes.append(UInt8(ascii: "+"))
        } else {
            bytes.append(contentsOf: [UInt8(ascii: "%"), hexDigits[Int(byte >> 4)], hexDigits[Int(byte & 0x0F)]])
        }
    }

    /// Ruby's `CGI.unescape`: `+` as a space and `%XX` as its byte; a `%` not followed by two hexadecimal digits is
    /// kept. The result is never longer than the input.
    private static func percentDecoded(_ bytes: [UInt8]) -> [UInt8] {
        var decoded: [UInt8] = []
        decoded.reserveCapacity(bytes.count)
        var position = 0
        while position < bytes.count {
            let byte = bytes[position]
            if byte == UInt8(ascii: "%"), position + 2 < bytes.count,
                let high = ASCII.hexDigitValue(bytes[position + 1]), let low = ASCII.hexDigitValue(bytes[position + 2])
            {
                decoded.append(UInt8(truncatingIfNeeded: high << 4 | low))
                position += 3
                continue
            }
            decoded.append(byte == UInt8(ascii: "+") ? 0x20 : byte)
            position += 1
        }
        return decoded
    }
}
