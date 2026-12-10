extension LiquidValue {
    /// Whether the two values are the same case with equal payloads. Strings are equal when their UTF-8 bytes are,
    /// as Ruby compares them: a precomposed `"é"` differs from `"e"` followed by a combining accent. Numbers compare
    /// as Swift does, so `.double(.nan)` differs from itself, and `.int(1)` from `.double(1)`.
    public static func == (lhs: LiquidValue, rhs: LiquidValue) -> Bool {
        switch (lhs, rhs) {
        case (.null, .null): true
        case (.bool(let left), .bool(let right)): left == right
        case (.int(let left), .int(let right)): left == right
        case (.double(let left), .double(let right)): left == right
        case (.string(let left), .string(let right)), (.safe(let left), .safe(let right)):
            left.hasSameBytes(as: right)
        case (.array(let left), .array(let right)): left == right
        case (.object(let left), .object(let right)): left == right
        case (.range(let left), .range(let right)): left == right
        case (.drop(let left), .drop(let right)): left == right
        default: false
        }
    }

    /// Hashes the case and its payload, a string by its UTF-8 bytes, consistently with `==`.
    public func hash(into hasher: inout Hasher) {
        switch self {
        case .null: hasher.combine(0)
        case .bool(let value): combine(1, value, into: &hasher)
        case .int(let value): combine(2, value, into: &hasher)
        case .double(let value): combine(3, value, into: &hasher)
        case .string(let text): combine(4, ByteKey(text: text), into: &hasher)
        case .safe(let text): combine(5, ByteKey(text: text), into: &hasher)
        case .array(let elements): combine(6, elements, into: &hasher)
        case .object(let object): combine(7, object, into: &hasher)
        case .range(let range): combine(8, range, into: &hasher)
        case .drop(let drop): combine(9, drop, into: &hasher)
        }
    }

    private func combine(_ tag: Int, _ payload: some Hashable, into hasher: inout Hasher) {
        hasher.combine(tag)
        hasher.combine(payload)
    }
}
