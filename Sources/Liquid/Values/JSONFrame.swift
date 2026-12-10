/// An array or object the JSON reader has opened and not yet closed.
///
/// The reader keeps open containers on an explicit stack rather than recursing, so nesting never grows the call
/// stack; `maxDepth` bounds the stack, and with it the depth of the value built.
enum JSONFrame {
    case array([LiquidValue])
    /// An object, and the key whose value is being read.
    case object(LiquidObject, key: String)

    var closingByte: UInt8 {
        guard case .object = self else {
            return ASCII.closeSquare
        }
        return ASCII.closeBrace
    }

    /// The container as a value.
    var value: LiquidValue {
        switch self {
        case .array(let elements): .array(elements)
        case .object(let members, _): .object(members)
        }
    }

    /// Adds a member's value. The storage is moved out of `self` before it grows, so it is never copied.
    mutating func add(_ value: LiquidValue) {
        switch self {
        case .array(var elements):
            self = .array([])
            elements.append(value)
            self = .array(elements)
        case .object(var members, let key):
            self = .array([])
            members.updateValue(value, forKey: key)
            self = .object(members, key: key)
        }
    }
}
