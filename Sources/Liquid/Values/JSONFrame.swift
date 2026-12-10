/// An array or object the JSON reader has opened and not yet closed.
///
/// The reader keeps open containers on an explicit stack rather than recursing, so nesting never grows the call
/// stack; `maxDepth` bounds the stack, and with it the depth of the value built.
struct JSONFrame {
    let isObject: Bool
    var elements: [LiquidValue] = []
    var members = LiquidObject()
    /// The key whose value is being read, in an object.
    var key = ""

    init(isObject: Bool) {
        self.isObject = isObject
    }

    var closingByte: UInt8 {
        isObject ? ASCII.closeBrace : ASCII.closeSquare
    }

    mutating func add(_ value: LiquidValue) {
        guard isObject else {
            elements.append(value)
            return
        }
        members.updateValue(value, forKey: key)
    }

    /// The finished container, moving its storage out of the frame.
    mutating func take() -> LiquidValue {
        guard isObject else {
            defer { elements = [] }
            return .array(elements)
        }
        defer { members = LiquidObject() }
        return .object(members)
    }
}
