extension LiquidValue {
    /// Reads a JSON document, keeping the order of every object's keys as the document writes them.
    ///
    /// The document is RFC 8259 JSON in UTF-8, read strictly: trailing commas, comments, leading zeros, a byte order
    /// mark, unescaped control characters, lone surrogate escapes, invalid UTF-8 and anything after the value are
    /// errors. The top-level value may be a scalar.
    ///
    /// The result follows Ruby's `JSON.parse`, which is what a Liquid template sees in Shopify:
    ///
    /// - Objects become ``object(_:)`` with their keys in document order, so `first`, `last`, `for` loops and the
    ///   inspected output of an object see the document's order. When a key appears twice, the last value wins and
    ///   the key keeps the position where it first appeared, as in a Ruby `Hash`.
    /// - A number written without a fraction or an exponent becomes ``int(_:)`` when it fits an `Int`; any other
    ///   number becomes ``double(_:)``, so `1.0` and `1e2` are doubles and `-0` is the integer `0`, while `-0.0`
    ///   keeps its sign. Integers beyond `Int` become the nearest `Double`; numbers too small for a `Double` become
    ///   `0.0`; numbers too large for one, such as `1e400`, are an error.
    ///
    /// Reading takes time linear in the document's length and never recurses, so a hostile document cannot exhaust
    /// the stack. The value built takes memory proportional to the document; cap the size of documents you accept
    /// before reading them.
    ///
    /// ```swift
    /// let product = try LiquidValue(json: Array(#"{"title": "Shirt", "sizes": ["S", "M"]}"#.utf8))
    /// ```
    ///
    /// - Parameters:
    ///   - json: The document's UTF-8 bytes, such as a `[UInt8]`, an `ArraySlice<UInt8>` or a `Data`.
    ///   - maxDepth: The deepest nesting of arrays and objects accepted. `0`, or less, accepts scalars only.
    /// - Throws: ``LiquidJSONError`` with the kind of problem and its byte offset, line and column:
    ///   ``LiquidJSONError/Kind/depthExceeded`` when arrays and objects nest deeper than `maxDepth`.
    public init(json: some Collection<UInt8>, maxDepth: Int = LiquidValue.defaultMaxDecodingDepth) throws {
        var reader = JSONReader(bytes: Array(json), maxDepth: maxDepth)
        self = try reader.readDocument()
    }

    /// Reads a JSON document from a string, keeping the order of every object's keys as the document writes them.
    ///
    /// This reads the string's UTF-8 bytes exactly as ``init(json:maxDepth:)-(Collection<UInt8>,_)`` does; see it for the
    /// grammar, how numbers and repeated keys are read, and the errors.
    ///
    /// ```swift
    /// let article = try LiquidValue(json: #"{"title": "Hello", "tags": ["news", "swift"]}"#)
    /// ```
    ///
    /// - Parameters:
    ///   - json: The document.
    ///   - maxDepth: The deepest nesting of arrays and objects accepted. `0`, or less, accepts scalars only.
    /// - Throws: ``LiquidJSONError`` with the kind of problem and its byte offset, line and column.
    public init(json: String, maxDepth: Int = LiquidValue.defaultMaxDecodingDepth) throws {
        try self.init(json: Array(json.utf8), maxDepth: maxDepth)
    }
}
