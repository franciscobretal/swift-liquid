extension LiquidValue {
    /// The value under `key`, as a dot lookup such as `article.tags.size` reads it, or `nil` when there is none:
    /// ``lookup(_:commands:)`` with the `size`, `first` and `last` commands allowed.
    package func lookup(_ key: LiquidValue) -> LiquidValue? {
        lookup(key, commands: true)
    }

    /// The value under `key`, or `nil` when there is none.
    ///
    /// An object returns the value under a string key; an array the element at an integer index, counting back
    /// from the end when it is negative. With `commands`, as for a dot lookup but not for `["size"]`, as in Shopify,
    /// `size`, `first` and `last` also work on arrays, objects (`first` is the first key-value pair), ranges and
    /// strings (counting and taking Unicode scalars, as Ruby counts characters), unless an object holds a key of that
    /// name; `size` also works on an integer, which is Ruby's eight bytes, as the `size` filter reports. A drop
    /// answers with ``LiquidDrop/value(for:)``, then with its size and elements, then with the value its
    /// `toLiquid()` stands for, which is never followed to another drop.
    package func lookup(_ key: LiquidValue, commands: Bool) -> LiquidValue? {
        switch self {
        case .object(let object): object.lookup(key, commands: commands)
        case .array(let elements): Self.lookup(key, in: elements, commands: commands)
        case .string(let text), .safe(let text): commands ? Self.lookup(key, in: text) : nil
        case .range(let range): commands ? range.lookup(key) : nil
        case .int: commands && key.stringValue == "size" ? .int(MemoryLayout<Int>.size) : nil
        case .drop(let drop): Self.lookup(key, in: drop.base, commands: commands)
        default: nil
        }
    }

    private static func lookup(_ key: LiquidValue, in elements: [LiquidValue], commands: Bool) -> LiquidValue? {
        if case .int(let index) = key {
            let position = index < 0 ? elements.count + index : index
            return elements.indices.contains(position) ? elements[position] : nil
        }
        guard commands else {
            return nil
        }
        switch key.stringValue?.asKeyword {
        case "size": return .int(elements.count)
        case "first": return elements.first
        case "last": return elements.last
        default: return nil
        }
    }

    /// The number of Unicode scalars in `text`, Ruby's `String#size`: one per UTF-8 byte that is not a
    /// continuation byte, counted in one pass without decoding. ASCII text has one per byte, and is not read.
    package static func scalarCount(_ text: String) -> Int {
        guard !text.isASCII else {
            return text.utf8.count
        }
        return text.utf8.reduce(0) { count, byte in byte & 0xC0 == 0x80 ? count : count + 1 }
    }

    private static func lookup(_ key: LiquidValue, in text: String) -> LiquidValue? {
        switch key.stringValue?.asKeyword {
        case "size": return .int(scalarCount(text))
        case "first": return .string(text.unicodeScalars.first.map { String($0) } ?? "")
        case "last": return .string(text.unicodeScalars.last.map { String($0) } ?? "")
        default: return nil
        }
    }

    private static func lookup(_ key: LiquidValue, in drop: any LiquidDrop, commands: Bool) -> LiquidValue? {
        guard let name = key.stringValue ?? key.outputPiece?.text else {
            return nil
        }
        if let value = drop.value(for: name) {
            return value
        }
        switch name.asKeyword {
        case "size" where commands: return drop.liquidSize.map(LiquidValue.int)
        case "first" where commands: return drop.liquidElements?.first
        case "last" where commands: return drop.liquidElements?.last
        default: break
        }
        guard let plain = drop.toLiquid() else {
            return nil
        }
        if case .drop = plain {
            return nil
        }
        return plain.lookup(key, commands: commands)
    }
}

extension LiquidObject {
    fileprivate func lookup(_ key: LiquidValue, commands: Bool) -> LiquidValue? {
        guard let name = key.stringValue else {
            return nil
        }
        if let value = self[name] {
            return value
        }
        guard commands else {
            return nil
        }
        switch name.asKeyword {
        case "size": return .int(count)
        case "first": return pair(at: 0).map { .array([.string($0.key), $0.value]) }
        default: return nil
        }
    }
}

extension LiquidRange {
    fileprivate func lookup(_ key: LiquidValue) -> LiquidValue? {
        switch key.stringValue?.asKeyword {
        case "size": return count.map(LiquidValue.int)
        case "first": return .int(lowerBound)
        case "last": return .int(upperBound)
        default: return nil
        }
    }
}
