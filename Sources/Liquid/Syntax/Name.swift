/// A name a template spells, such as a variable, a key after a dot or a loop variable, with whether it is ASCII,
/// which rendering asks on every read, worked out once, when the template is parsed.
package struct Name: Sendable {
    /// The name as the template spells it.
    package let text: String
    /// Whether the text is ASCII, so that `String` compares it with other ASCII text byte for byte.
    let isASCII: Bool

    package init(_ text: String) {
        self.text = text
        isASCII = text.isASCII
    }

    /// The render score of hashing or comparing the name once, at the rate for text. It is worked out from the
    /// name's length, which a string keeps, on each call.
    var cost: Int {
        LiquidValue.textCost(text.utf8.count)
    }

    /// Whether the name is `self`, which reads the scope's `self` object when no variable has the name. The length is
    /// checked first, so a long name is never compared.
    var isSelf: Bool {
        text.utf8.count == 4 && text == "self"
    }

    /// Whether both names hold the same UTF-8 bytes, as ``Swift/String/hasSameBytes(as:)`` tells, without asking
    /// either string again whether it is ASCII.
    func hasSameBytes(as other: Name) -> Bool {
        guard isASCII == other.isASCII, text.utf8.count == other.text.utf8.count else {
            return false
        }
        return isASCII ? text == other.text : text.utf8.elementsEqual(other.text.utf8)
    }
}

extension Name: Hashable {
    /// Whether both names hold the same bytes: names are told apart as the renderer tells them apart.
    package static func == (lhs: Name, rhs: Name) -> Bool {
        lhs.hasSameBytes(as: rhs)
    }

    package func hash(into hasher: inout Hasher) {
        hasher.combine(ByteKey(text: text))
    }
}

extension Name: ExpressibleByStringLiteral {
    package init(stringLiteral value: String) {
        self.init(value)
    }
}

extension Name: CustomStringConvertible {
    /// The name as the template spells it.
    package var description: String {
        text
    }
}
