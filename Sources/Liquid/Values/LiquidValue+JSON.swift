extension LiquidValue {
    /// Reads a JSON document, keeping the order of every object's keys as the document writes them.
    ///
    /// Numbers and repeated keys are read as Ruby's `JSON.parse` reads them, which is what a Liquid template sees in
    /// Shopify:
    ///
    /// - Objects become ``object(_:)`` with their keys in document order, so `first`, `for` loops and the inspected
    ///   output of an object see the document's order. When a key appears twice, the last value wins and the key
    ///   keeps the position where it first appeared, as in a Ruby `Hash`.
    /// - A number written without a fraction or an exponent becomes ``int(_:)`` when it fits an `Int`; any other
    ///   number becomes ``double(_:)``, so `1.0` and `1e2` are doubles and `-0` is the integer `0`, while `-0.0`
    ///   keeps its sign. Numbers too small for a `Double` become `0.0`.
    ///
    /// The grammar is RFC 8259's, read strictly, which makes the reader stricter than Ruby's `json` gem in a few
    /// places. Trailing commas, comments, leading zeros, a byte order mark, unescaped control characters, unknown
    /// escapes, a `\u` escape of a lone surrogate, invalid UTF-8 and anything after the value are errors. An
    /// integer beyond `Int` becomes the nearest `Double`, losing precision and printing in exponent form, where Ruby
    /// keeps a `Bignum`; a number too large for a `Double`, such as `1e400`, is an error, where Ruby gives
    /// `Infinity`. Nesting up to ``maxSafeDecodingDepth`` (128) levels is read, where Ruby's `max_nesting` stops
    /// at 100 by default. The top-level value may be a scalar.
    ///
    /// Reading takes time linear in the document's length and never recurses. Nesting is capped at `maxDepth`,
    /// which may lower ``maxSafeDecodingDepth`` but not raise it: freeing, comparing, hashing and rendering a value
    /// recurse once per level, so the cap is what keeps a hostile document from exhausting the stack after it is
    /// read. The value built takes memory proportional to the document: about 25 times its size, and up to 40 while
    /// arrays grow, for an array of one-digit numbers, the worst case, and about 5 times for typical data. Cap the
    /// size of documents you accept before reading them.
    ///
    /// ```swift
    /// let product = try LiquidValue(json: Array(#"{"title": "Shirt", "sizes": ["S", "M"]}"#.utf8))
    /// ```
    ///
    /// - Parameters:
    ///   - json: The document's UTF-8 bytes, such as a `[UInt8]`, an `ArraySlice<UInt8>` or a `Data`.
    ///   - maxDepth: The deepest nesting of arrays and objects accepted, from `0`, which accepts scalars only, to
    ///     ``maxSafeDecodingDepth``. Values outside that range are clamped to it.
    /// - Throws: ``LiquidJSONError`` with the kind of problem and its byte offset, line and column:
    ///   ``LiquidJSONError/Kind/depthExceeded`` when arrays and objects nest deeper than `maxDepth`.
    public init(
        json: some Collection<UInt8>, maxDepth: Int = LiquidValue.defaultMaxDecodingDepth
    ) throws(LiquidJSONError) {
        var reader = JSONReader(bytes: Array(json), maxDepth: maxDepth)
        self = try reader.readDocument()
    }

    /// Reads a JSON document from a string, keeping the order of every object's keys as the document writes them.
    ///
    /// This reads the string's UTF-8 bytes exactly as ``init(json:maxDepth:)-(Collection<UInt8>,_)`` does; see it
    /// for the grammar, how numbers and repeated keys are read, the nesting cap and the errors.
    ///
    /// ```swift
    /// let article = try LiquidValue(json: #"{"title": "Hello", "tags": ["news", "swift"]}"#)
    /// ```
    ///
    /// - Parameters:
    ///   - json: The document.
    ///   - maxDepth: The deepest nesting of arrays and objects accepted, clamped to `0...`
    ///     ``maxSafeDecodingDepth``.
    /// - Throws: ``LiquidJSONError`` with the kind of problem and its byte offset, line and column.
    public init(json: String, maxDepth: Int = LiquidValue.defaultMaxDecodingDepth) throws(LiquidJSONError) {
        try self.init(json: Array(json.utf8), maxDepth: maxDepth)
    }
}
