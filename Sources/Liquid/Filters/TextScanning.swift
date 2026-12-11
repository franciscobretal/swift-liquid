/// Byte-level tests and trims for UTF-8 text, as Ruby's string methods define them.
enum TextScanning {
    /// The longest text, in bytes, a filter reads from the string itself rather than from a copy of its bytes.
    /// Reading a string a byte at a time is several times slower than reading an array, but the copy is an
    /// allocation, which short text does not pay back.
    static let shortText = 64

    /// What Ruby's `strip` removes: whitespace and NUL.
    static func isStrippable(_ byte: UInt8) -> Bool {
        byte == 0 || ASCII.isWhitespace(byte)
    }

    /// `bytes` without leading and trailing bytes matching `isTrimmed`.
    static func trimmed(_ bytes: ArraySlice<UInt8>, _ isTrimmed: (UInt8) -> Bool) -> ArraySlice<UInt8> {
        trimmedEnd(trimmedStart(bytes, isTrimmed), isTrimmed)
    }

    /// `bytes` without leading bytes matching `isTrimmed`.
    static func trimmedStart(_ bytes: ArraySlice<UInt8>, _ isTrimmed: (UInt8) -> Bool) -> ArraySlice<UInt8> {
        bytes.drop(while: isTrimmed)
    }

    /// `bytes` without trailing bytes matching `isTrimmed`.
    static func trimmedEnd(_ bytes: ArraySlice<UInt8>, _ isTrimmed: (UInt8) -> Bool) -> ArraySlice<UInt8> {
        guard let last = bytes.lastIndex(where: { !isTrimmed($0) }) else {
            return bytes[bytes.startIndex..<bytes.startIndex]
        }
        return bytes[...last]
    }

    /// Text from UTF-8 bytes that came from valid text, split only at ASCII bytes.
    static func text<Bytes: Collection>(_ bytes: Bytes) -> String where Bytes.Element == UInt8 {
        String(decoding: bytes, as: UTF8.self)
    }
}
