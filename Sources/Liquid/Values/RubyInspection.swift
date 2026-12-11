/// Writes values the way Ruby's `inspect` shows them, which is how Shopify Liquid outputs a hash (`{"a"=>1}`) and
/// how its filters read an array or a hash as text (`["a", nil]`).
///
/// The text is handed over piece by piece through a throwing callback, so a caller that counts bytes, such as the
/// output buffer of a render or a filter's limit, stops the walk as soon as the text grows too large.
enum RubyInspection {
    /// The deepest nesting inspected. A value nested deeper fails with ``ValueTraversalFailure/tooDeep``, as a value
    /// that contains itself makes Ruby fail with a stack error.
    static let maxDepth = LiquidValue.maxTraversalDepth

    /// The inspected text of `value`, visiting at most ``LiquidValue/defaultTraversalBudget`` elements.
    ///
    /// - Throws: ``ValueTraversalFailure`` when the value nests too deeply or holds too many elements.
    static func inspect(_ value: LiquidValue) throws -> String {
        var text = ""
        var budget = LiquidValue.defaultTraversalBudget
        try write(value, visit: { try LiquidValue.spend(&budget) }) { text += $0 }
        return text
    }

    /// Hands the inspected text of `value` to `append`, piece by piece, calling `visit` before each element.
    ///
    /// - Throws: ``ValueTraversalFailure/tooDeep`` past ``maxDepth``, and whatever `visit` and `append` throw.
    static func write(
        _ value: LiquidValue, visit: () throws -> Void = {}, _ append: (String) throws -> Void
    ) throws {
        try write(value, visit, append, depth: 0)
    }

    private static func write(
        _ value: LiquidValue, _ visit: () throws -> Void, _ append: (String) throws -> Void, depth: Int
    ) throws {
        guard depth < maxDepth else {
            throw ValueTraversalFailure.tooDeep
        }
        try visit()
        switch value.resolvedForOutput {
        case .drop(let drop) where drop.base is SelfDrop: try append(SelfDrop.text)
        case .null, .drop: try append("nil")
        case .string(let string), .safe(let string): try writeQuoted(string, append)
        case .array(let elements): try writeArray(elements, visit, append, depth: depth)
        case .object(let object): try writeObject(object, visit, append, depth: depth)
        case .double(let number):
            try visitFloat(visit)
            try append(RubyFloat.text(number))
        case let scalar: try append(scalar.outputText)
        }
    }

    /// Visits a float ``RubyFloat/writingPoints`` more times, so that writing it is counted as it costs.
    static func visitFloat(_ visit: () throws -> Void) throws {
        for _ in 0..<RubyFloat.writingPoints {
            try visit()
        }
    }

    private static func writeArray(
        _ elements: [LiquidValue], _ visit: () throws -> Void, _ append: (String) throws -> Void, depth: Int
    ) throws {
        try append("[")
        for (position, element) in elements.enumerated() {
            try append(position == 0 ? "" : ", ")
            try write(element, visit, append, depth: depth + 1)
        }
        try append("]")
    }

    private static func writeObject(
        _ object: LiquidObject, _ visit: () throws -> Void, _ append: (String) throws -> Void, depth: Int
    ) throws {
        try append("{")
        for (position, pair) in object.enumerated() {
            try append(position == 0 ? "" : ", ")
            try writeQuoted(pair.key, append)
            try append("=>")
            try write(pair.value, visit, append, depth: depth + 1)
        }
        try append("}")
    }

    /// Writes `string` as Ruby's `String#inspect` does: quoted, with quotes, backslashes, control characters and
    /// the `#` that would start an interpolation escaped. Long strings are handed over in pieces.
    static func writeQuoted(_ string: String, _ append: (String) throws -> Void) rethrows {
        var pending = "\""
        var previousWasHash = false
        for scalar in string.unicodeScalars {
            if previousWasHash {
                pending += scalar == "{" || scalar == "$" || scalar == "@" ? "\\#" : "#"
            }
            previousWasHash = scalar == "#"
            if !previousWasHash {
                appendEscaped(scalar, to: &pending)
            }
            if pending.utf8.count >= 4096 {
                try append(pending)
                pending = ""
            }
        }
        try append(pending + (previousWasHash ? "#\"" : "\""))
    }

    private static func appendEscaped(_ scalar: Unicode.Scalar, to text: inout String) {
        guard let escape = escaped(scalar) else {
            text.unicodeScalars.append(scalar)
            return
        }
        text += escape
    }

    /// The escape Ruby writes for `scalar`, or `nil` when it writes the character as it is.
    private static func escaped(_ scalar: Unicode.Scalar) -> String? {
        switch scalar {
        case "\"": "\\\""
        case "\\": "\\\\"
        case "\n": "\\n"
        case "\t": "\\t"
        case "\r": "\\r"
        case "\u{0C}": "\\f"
        case "\u{0B}": "\\v"
        case "\u{08}": "\\b"
        case "\u{07}": "\\a"
        case "\u{1B}": "\\e"
        default: isPrintable(scalar) ? nil : unicodeEscape(scalar.value)
        }
    }

    /// Whether Ruby writes `scalar` as it is: everything but control characters, line and paragraph separators and
    /// unassigned code points, which Ruby writes as `\u` escapes. Which code points are unassigned follows the
    /// Unicode version of the Swift runtime, which can be newer than Ruby's.
    private static func isPrintable(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .control, .lineSeparator, .paragraphSeparator, .unassigned, .surrogate: false
        default: true
        }
    }

    /// `\uXXXX` for a code point in the Basic Multilingual Plane, `\u{XXXXX}` above it, in uppercase hexadecimal.
    private static func unicodeEscape(_ value: UInt32) -> String {
        let digits = hexDigits(value)
        guard value > 0xFFFF else {
            return "\\u" + String(repeating: "0", count: max(0, 4 - digits.count)) + digits
        }
        return "\\u{" + digits + "}"
    }

    /// `value` in uppercase hexadecimal, without leading zeros.
    private static func hexDigits(_ value: UInt32) -> String {
        var digits = ""
        var rest = value
        repeat {
            digits = hexByte(UInt8(rest & 0x0F)).suffix(1) + digits
            rest >>= 4
        } while rest > 0
        return digits
    }

    /// `byte` as two uppercase hexadecimal digits.
    static func hexByte(_ byte: UInt8) -> String {
        let digits = Array("0123456789ABCDEF".utf8)
        return String(decoding: [digits[Int(byte >> 4)], digits[Int(byte & 0x0F)]], as: UTF8.self)
    }
}
