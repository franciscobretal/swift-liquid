/// An error raised while reading JSON into a ``LiquidValue`` with ``LiquidValue/init(json:maxDepth:)-(Collection<UInt8>,_)``,
/// with what went wrong and where.
///
/// Its `description` joins the parts: `JSON syntax error at line 1, column 9 (byte 8): Expected ':' after an object
/// key`. Match on ``kind`` to decide what to do; ``message`` may be reworded in any release.
public struct LiquidJSONError: Error, Sendable, Hashable {
    /// The category of the error.
    public let kind: Kind
    /// A human-readable explanation.
    public let message: String
    /// The offset from the start of the document, in UTF-8 bytes, of the byte that could not be read, or the length
    /// of the document when it ends too early.
    public let offset: Int
    /// The line of ``offset``, counted from 1. Lines end at `\n`.
    public let line: Int
    /// The column of ``offset``, counted from 1 in Unicode scalars.
    public let column: Int

    /// Creates an error.
    ///
    /// - Parameters:
    ///   - kind: The category of the error.
    ///   - message: A human-readable explanation.
    ///   - offset: The offset in UTF-8 bytes of the byte that could not be read.
    ///   - line: The line of `offset`, counted from 1.
    ///   - column: The column of `offset`, counted from 1 in Unicode scalars.
    public init(kind: Kind, message: String, offset: Int, line: Int, column: Int) {
        self.kind = kind
        self.message = message
        self.offset = offset
        self.line = line
        self.column = column
    }
}

extension LiquidJSONError: CustomStringConvertible {
    /// The message, prefixed with the kind and the location.
    public var description: String {
        "JSON \(kind) error at line \(line), column \(column) (byte \(offset)): \(message)"
    }
}
