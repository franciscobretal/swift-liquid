extension LiquidValue: Decodable {
    /// The deepest nesting of arrays and objects any decoding or reading accepts: 128 levels.
    ///
    /// Freeing, comparing, hashing and rendering a value recurse once per level, as decoding one with a `Decoder`
    /// does, so a value nested deeper than this could exhaust the stack of the thread that handles it. A host may
    /// lower the nesting cap below this, but not raise it. At this depth, every one of those fits in a 512 KiB stack
    /// in debug builds.
    public static let maxSafeDecodingDepth = 128

    /// The deepest nesting of arrays and objects decoded unless the decoder's `userInfo` sets a lower limit with
    /// `userInfo.liquidMaxDecodingDepth`, and read by ``init(json:maxDepth:)-(Collection<UInt8>,_)`` unless it
    /// passes a lower one: ``maxSafeDecodingDepth``, 128 levels.
    public static let defaultMaxDecodingDepth = maxSafeDecodingDepth

    /// The `userInfo` key under which a decoder holds its nesting limit, an `Int`.
    static let maxDecodingDepthKey = CodingUserInfoKey(rawValue: "swift-liquid.maxDecodingDepth")

    /// Decodes a value from any decoder, typically JSON at the host's edge.
    ///
    /// Numbers that fit an `Int` become ``int(_:)``, other numbers ``double(_:)``. Object keys keep the order in
    /// which the decoder lists them; `JSONDecoder` does not promise the document's order, and reads a number such as
    /// `1.0` as an integer. To keep the document's order, as Ruby's hashes do, read JSON with
    /// ``init(json:maxDepth:)-(Collection<UInt8>,_)`` instead.
    ///
    /// - Throws: `DecodingError.dataCorrupted` when arrays and objects nest deeper than the decoder's
    ///   `userInfo.liquidMaxDecodingDepth`, or ``defaultMaxDecodingDepth`` when it sets none. A limit above
    ///   ``maxSafeDecodingDepth`` is lowered to it.
    public init(from decoder: any Decoder) throws {
        if let container = try? decoder.container(keyedBy: LiquidCodingKey.self) {
            try LiquidValue.checkDepth(decoder)
            self = .object(try LiquidValue.decodeObject(container))
            return
        }
        if let container = try? decoder.unkeyedContainer() {
            try LiquidValue.checkDepth(decoder)
            self = .array(try LiquidValue.decodeArray(container))
            return
        }
        self = try LiquidValue.decodeScalar(try decoder.singleValueContainer())
    }

    private static func checkDepth(_ decoder: any Decoder) throws {
        let maxDepth = min(decoder.userInfo.liquidMaxDecodingDepth ?? defaultMaxDecodingDepth, maxSafeDecodingDepth)
        guard decoder.codingPath.count < maxDepth else {
            let description = "Arrays and objects are nested deeper than the limit of \(maxDepth) levels"
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: description))
        }
    }

    private static func decodeObject(_ container: KeyedDecodingContainer<LiquidCodingKey>) throws -> LiquidObject {
        var object = LiquidObject()
        for key in container.allKeys {
            object[key.stringValue] = try container.decode(LiquidValue.self, forKey: key)
        }
        return object
    }

    private static func decodeArray(_ container: any UnkeyedDecodingContainer) throws -> [LiquidValue] {
        var container = container
        var elements: [LiquidValue] = []
        if let count = container.count {
            elements.reserveCapacity(count)
        }
        while !container.isAtEnd {
            elements.append(try container.decode(LiquidValue.self))
        }
        return elements
    }

    private static func decodeScalar(_ container: any SingleValueDecodingContainer) throws -> LiquidValue {
        if container.decodeNil() {
            return .null
        }
        if let value = try? container.decode(Bool.self) {
            return .bool(value)
        }
        if let value = try? container.decode(Int.self) {
            return .int(value)
        }
        if let value = try? container.decode(Double.self) {
            return .double(value)
        }
        return .string(try container.decode(String.self))
    }
}

extension Dictionary where Key == CodingUserInfoKey {
    /// The deepest nesting of arrays and objects a ``LiquidValue`` decoded with this `userInfo` may hold, or `nil`
    /// for ``LiquidValue/defaultMaxDecodingDepth``.
    ///
    /// Set it on a decoder before decoding: `decoder.userInfo.liquidMaxDecodingDepth = 32`. A deeper document
    /// fails with `DecodingError.dataCorrupted`. A limit above ``LiquidValue/maxSafeDecodingDepth`` is lowered to
    /// it. The key is `CodingUserInfoKey(rawValue: "swift-liquid.maxDecodingDepth")`, holding an `Int`.
    public var liquidMaxDecodingDepth: Int? {
        get {
            LiquidValue.maxDecodingDepthKey.flatMap { self[$0] as? Int }
        }
        set {
            guard let key = LiquidValue.maxDecodingDepthKey else {
                return
            }
            self[key] = newValue.flatMap { $0 as? Value }
        }
    }
}
