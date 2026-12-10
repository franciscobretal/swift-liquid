/// Reads an RFC 8259 JSON document into a ``LiquidValue``, keeping the order of object keys.
///
/// The reader works on UTF-8 bytes in one pass, in time linear in the document's length. Open arrays and objects sit
/// on an explicit stack, checked against `maxDepth` before each push, so a deep document can neither recurse nor
/// build a value deeper than the limit.
struct JSONReader {
    let bytes: [UInt8]
    let maxDepth: Int
    var position = 0
    private var current: JSONFrame?
    private var parents: [JSONFrame] = []

    init(bytes: [UInt8], maxDepth: Int) {
        self.bytes = bytes
        self.maxDepth = max(0, maxDepth)
    }

    /// The value the whole document holds.
    mutating func readDocument() throws -> LiquidValue {
        var completed = try beginValue()
        while true {
            guard let value = completed else {
                completed = try beginValue()
                continue
            }
            guard current != nil else {
                return try finish(value)
            }
            completed = try add(value)
        }
    }

    /// Reads a scalar, or opens a container and returns `nil` once it is ready for its first member's value. An empty
    /// container is closed at once and returned.
    private mutating func beginValue() throws -> LiquidValue? {
        skipWhitespace()
        guard let byte = peek() else {
            throw error(.syntax, "Expected a value, but the document ended")
        }
        switch byte {
        case ASCII.openBrace, ASCII.openSquare: return try open(isObject: byte == ASCII.openBrace)
        case ASCII.doubleQuote: return .string(try readString())
        case UInt8(ascii: "t"): return try readLiteral("true", .bool(true))
        case UInt8(ascii: "f"): return try readLiteral("false", .bool(false))
        case UInt8(ascii: "n"): return try readLiteral("null", .null)
        case ASCII.dash, ASCII.zero...UInt8(ascii: "9"): return try readNumber()
        default: throw error(.syntax, "Expected a value, found \(Self.describe(byte))")
        }
    }

    private mutating func open(isObject: Bool) throws -> LiquidValue? {
        guard parents.count + (current == nil ? 0 : 1) < maxDepth else {
            throw error(.depthExceeded, "Arrays and objects are nested deeper than the limit of \(maxDepth) levels")
        }
        position += 1
        var frame = JSONFrame(isObject: isObject)
        skipWhitespace()
        if peek() == frame.closingByte {
            position += 1
            return frame.take()
        }
        if isObject {
            frame.key = try readKey()
        }
        if let current {
            parents.append(current)
        }
        current = frame
        return nil
    }

    /// Adds a member's value to the open container, then reads the comma before the next member, returning `nil`, or
    /// the closing bracket, returning the finished container.
    private mutating func add(_ value: LiquidValue) throws -> LiquidValue? {
        current?.add(value)
        skipWhitespace()
        let isObject = current?.isObject == true
        let closing = isObject ? ASCII.closeBrace : ASCII.closeSquare
        let byte = peek()
        if byte == closing {
            position += 1
            return close()
        }
        guard byte == ASCII.comma else {
            throw unexpected("Expected ',' or \(Self.describe(closing))")
        }
        position += 1
        if isObject {
            let key = try readKey()
            current?.key = key
        }
        return nil
    }

    private mutating func close() -> LiquidValue? {
        let finished = current?.take()
        current = parents.popLast()
        return finished
    }

    /// Reads an object key and the colon after it.
    private mutating func readKey() throws -> String {
        skipWhitespace()
        guard peek() == ASCII.doubleQuote else {
            throw unexpected("Expected a string key")
        }
        let key = try readString()
        skipWhitespace()
        guard peek() == ASCII.colon else {
            throw unexpected("Expected ':' after an object key")
        }
        position += 1
        return key
    }

    private mutating func finish(_ value: LiquidValue) throws -> LiquidValue {
        skipWhitespace()
        guard position == bytes.count else {
            throw unexpected("Expected the end of the document after its value")
        }
        return value
    }

    private mutating func readLiteral(_ word: String, _ value: LiquidValue) throws -> LiquidValue {
        let length = word.utf8.count
        let end = min(position + length, bytes.count)
        let matched = zip(bytes[position..<end], word.utf8).prefix { $0 == $1 }.count
        guard matched == length else {
            position += matched
            throw unexpected("Expected '\(word)'")
        }
        position = end
        return value
    }

    private mutating func skipWhitespace() {
        while let byte = peek(), Self.isWhitespace(byte) {
            position += 1
        }
    }

    /// Space, tab, line feed and carriage return: the only whitespace JSON allows.
    private static func isWhitespace(_ byte: UInt8) -> Bool {
        byte == ASCII.space || byte == ASCII.newline || byte == ASCII.tab || byte == ASCII.carriageReturn
    }

    func peek() -> UInt8? {
        position < bytes.count ? bytes[position] : nil
    }

    /// An error at the current position naming what was found there, or that the document ended.
    func unexpected(_ expectation: String) -> LiquidJSONError {
        guard let byte = peek() else {
            return error(.syntax, "\(expectation), but the document ended")
        }
        return error(.syntax, "\(expectation), found \(Self.describe(byte))")
    }

    func error(_ kind: LiquidJSONError.Kind, _ message: String, at offset: Int? = nil) -> LiquidJSONError {
        var resolver = LocationResolver(source: bytes, templateName: "")
        let location = resolver.location(at: offset ?? position)
        return LiquidJSONError(
            kind: kind, message: message, offset: location.offset, line: location.line, column: location.column)
    }

    /// A byte as an error message shows it: printable ASCII quoted, anything else in hexadecimal.
    static func describe(_ byte: UInt8) -> String {
        guard byte > ASCII.space, byte < 0x7F else {
            return "byte 0x" + hex(byte)
        }
        return "'\(Character(Unicode.Scalar(byte)))'"
    }
}
