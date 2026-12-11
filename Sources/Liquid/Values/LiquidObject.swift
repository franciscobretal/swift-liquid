/// An insertion-ordered map from strings to ``LiquidValue``s, the value behind ``LiquidValue/object(_:)``.
///
/// Keys iterate in the order they were first inserted, which is the order `for pair in object` and the `keys` filter
/// see. Small objects are searched linearly; larger ones keep a hash index, so lookups stay constant-time either way.
/// Equality ignores order, as Liquid's does: two objects are equal when they hold the same keys with equal values.
/// Keys are told apart by their UTF-8 bytes, as Ruby tells apart the keys of a hash, so a key written with a
/// precomposed accent and one written with a combining accent are different keys.
public struct LiquidObject: Sendable {
    private static let linearSearchLimit = 8

    private var storedKeys: [String]
    private var storedValues: [LiquidValue]
    private var index: [ByteKey: Int]
    /// At least the UTF-8 length of the longest key, so a longer key is known to be missing without hashing it.
    private var longestKey = 0
    /// Whether every key ever stored is ASCII, so `String` compares the keys with ASCII text byte for byte.
    private var keysAreASCII = true

    /// Creates an empty object.
    public init() {
        storedKeys = []
        storedValues = []
        index = [:]
    }

    /// Creates an object from key-value pairs, in order. A repeated key keeps its first position and its last value.
    public init<Pairs: Sequence>(_ pairs: Pairs) where Pairs.Element == (String, LiquidValue) {
        self.init()
        for (key, value) in pairs {
            self[key] = value
        }
    }

    /// The number of keys.
    public var count: Int {
        storedKeys.count
    }

    /// Whether the object holds no key.
    public var isEmpty: Bool {
        storedKeys.isEmpty
    }

    /// The keys, in insertion order.
    public var keys: [String] {
        storedKeys
    }

    /// The values, in the order of their keys.
    public var values: [LiquidValue] {
        storedValues
    }

    /// The value for `key`, or `nil` when the object does not hold it. Assigning `nil` removes the key.
    public subscript(key: String) -> LiquidValue? {
        get {
            position(of: key).map { storedValues[$0] }
        }
        set {
            guard let newValue else {
                removeValue(forKey: key)
                return
            }
            updateValue(newValue, forKey: key)
        }
    }

    /// Sets the value for `key`, appending the key when it is new, and returns the value it replaced.
    @discardableResult
    public mutating func updateValue(_ value: LiquidValue, forKey key: String) -> LiquidValue? {
        if let position = position(of: key) {
            let old = storedValues[position]
            storedValues[position] = value
            return old
        }
        storedKeys.append(key)
        storedValues.append(value)
        longestKey = Swift.max(longestKey, key.utf8.count)
        keysAreASCII = keysAreASCII && key.isASCII
        indexNewKey(key)
        return nil
    }

    /// Removes `key` and returns its value, or `nil` when the object did not hold it.
    @discardableResult
    public mutating func removeValue(forKey key: String) -> LiquidValue? {
        guard let position = position(of: key) else {
            return nil
        }
        storedKeys.remove(at: position)
        let removed = storedValues.remove(at: position)
        unindexRemovedKey(key, at: position)
        return removed
    }

    private func position(of key: String) -> Int? {
        guard key.utf8.count <= longestKey else {
            return nil
        }
        guard storedKeys.count > Self.linearSearchLimit else {
            return storedKeys.firstIndex { $0.hasSameBytes(as: key) }
        }
        return index[ByteKey(text: key)]
    }

    /// The value for a key the template spells, found as ``subscript(_:)`` finds it. A small object of ASCII keys,
    /// the common case, is searched with `String`'s own comparison, which is byte for byte between ASCII strings:
    /// whether the name is ASCII was worked out when it was parsed, and whether the keys are when they were stored.
    func value(for name: Name) -> LiquidValue? {
        guard keysAreASCII, storedKeys.count <= Self.linearSearchLimit else {
            return self[name.text]
        }
        let length = name.text.utf8.count
        guard name.isASCII, length <= longestKey else {
            return nil
        }
        return storedKeys.firstIndex { $0.utf8.count == length && $0 == name.text }.map { storedValues[$0] }
    }

    private mutating func indexNewKey(_ key: String) {
        guard storedKeys.count > Self.linearSearchLimit else {
            return
        }
        guard index.isEmpty else {
            index[ByteKey(text: key)] = storedKeys.count - 1
            return
        }
        rebuildIndex()
    }

    /// Drops `key` from the index and moves the keys after it one position down, without rehashing the others.
    private mutating func unindexRemovedKey(_ key: String, at position: Int) {
        guard storedKeys.count > Self.linearSearchLimit else {
            index = [:]
            return
        }
        index[ByteKey(text: key)] = nil
        for (offset, shifted) in storedKeys[position...].enumerated() {
            index[ByteKey(text: shifted)] = position + offset
        }
    }

    private mutating func rebuildIndex() {
        index = [:]
        guard storedKeys.count > Self.linearSearchLimit else {
            return
        }
        index.reserveCapacity(storedKeys.count)
        for (position, key) in storedKeys.enumerated() {
            index[ByteKey(text: key)] = position
        }
    }
}

extension LiquidObject: Sequence {
    /// Iterates the key-value pairs of an object in insertion order.
    public struct Iterator: IteratorProtocol {
        private let object: LiquidObject
        private var position = 0

        init(_ object: LiquidObject) {
            self.object = object
        }

        /// Returns the next pair, or `nil` after the last.
        public mutating func next() -> (key: String, value: LiquidValue)? {
            guard position < object.storedKeys.count else {
                return nil
            }
            defer { position += 1 }
            return (object.storedKeys[position], object.storedValues[position])
        }
    }

    /// Returns an iterator over the pairs in insertion order.
    public func makeIterator() -> Iterator {
        Iterator(self)
    }
}

extension LiquidObject {
    /// The pair at `position` in insertion order, or `nil` past the end, read without copying the object.
    package func pair(at position: Int) -> (key: String, value: LiquidValue)? {
        guard storedKeys.indices.contains(position) else {
            return nil
        }
        return (storedKeys[position], storedValues[position])
    }
}

extension LiquidObject: Hashable {
    /// Whether both objects hold the same keys with equal values, in any order.
    public static func == (lhs: LiquidObject, rhs: LiquidObject) -> Bool {
        guard lhs.count == rhs.count else {
            return false
        }
        return lhs.allSatisfy { rhs[$0.key] == $0.value }
    }

    /// Hashes the pairs independently of their order, consistently with `==`.
    public func hash(into hasher: inout Hasher) {
        let combined = self.reduce(0) { sum, pair in
            var entry = Hasher()
            entry.combine(ByteKey(text: pair.key))
            entry.combine(pair.value)
            return sum &+ entry.finalize()
        }
        hasher.combine(count)
        hasher.combine(combined)
    }
}

extension LiquidObject: ExpressibleByDictionaryLiteral {
    /// Creates an object from a literal, keeping the order of its keys.
    public init(dictionaryLiteral elements: (String, LiquidValue)...) {
        self.init(elements)
    }
}
