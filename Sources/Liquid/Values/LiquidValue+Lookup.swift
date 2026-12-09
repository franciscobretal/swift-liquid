extension LiquidValue {
    /// The value under `key`, as a path such as `article.tags[0]` or `article.tags.size` reads it, or `nil` when
    /// there is none.
    ///
    /// An object returns the value under a string key; an array the element at an integer index, counting back
    /// from the end when it is negative. `size`, `first` and `last` work on arrays, objects (`first` is the first
    /// key-value pair), ranges and strings (counting and taking Unicode scalars, as Ruby counts characters), unless an object holds a key of that name. A drop answers
    /// with ``LiquidDrop/value(for:)``, then with its size and elements.
    package func lookup(_ key: LiquidValue) -> LiquidValue? {
        switch self {
        case .object(let object): object.lookup(key)
        case .array(let elements): Self.lookup(key, in: elements)
        case .string(let text), .safe(let text): Self.lookup(key, in: text)
        case .range(let range): range.lookup(key)
        case .drop(let drop): Self.lookup(key, in: drop.base)
        default: nil
        }
    }

    private static func lookup(_ key: LiquidValue, in elements: [LiquidValue]) -> LiquidValue? {
        if case .int(let index) = key {
            let position = index < 0 ? elements.count + index : index
            return elements.indices.contains(position) ? elements[position] : nil
        }
        switch key.stringValue {
        case "size": return .int(elements.count)
        case "first": return elements.first
        case "last": return elements.last
        default: return nil
        }
    }

    private static func lookup(_ key: LiquidValue, in text: String) -> LiquidValue? {
        switch key.stringValue {
        case "size": return .int(text.unicodeScalars.count)
        case "first": return .string(text.unicodeScalars.first.map { String($0) } ?? "")
        case "last": return .string(text.unicodeScalars.last.map { String($0) } ?? "")
        default: return nil
        }
    }

    private static func lookup(_ key: LiquidValue, in drop: any LiquidDrop) -> LiquidValue? {
        let name = key.stringValue ?? key.outputText
        if let value = drop.value(for: name) {
            return value
        }
        switch name {
        case "size": return drop.liquidSize.map(LiquidValue.int)
        case "first": return drop.liquidElements?.first
        case "last": return drop.liquidElements?.last
        default: return drop.toLiquid()?.lookup(key)
        }
    }
}

extension LiquidObject {
    fileprivate func lookup(_ key: LiquidValue) -> LiquidValue? {
        guard let name = key.stringValue else {
            return nil
        }
        if let value = self[name] {
            return value
        }
        switch name {
        case "size": return .int(count)
        case "first":
            var pairs = makeIterator()
            return pairs.next().map { .array([.string($0.key), $0.value]) }
        default: return nil
        }
    }
}

extension LiquidRange {
    fileprivate func lookup(_ key: LiquidValue) -> LiquidValue? {
        switch key.stringValue {
        case "size": return count.map(LiquidValue.int)
        case "first": return .int(lowerBound)
        case "last": return .int(upperBound)
        default: return nil
        }
    }
}
