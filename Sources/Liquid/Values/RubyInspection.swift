/// Writes values the way Ruby's `inspect` shows them, which is how Shopify Liquid outputs a hash: `{"a"=>1}`.
enum RubyInspection {
    /// Nesting shown before the rest is elided as `...`, so that inspecting host data never recurses without bound.
    static let maxDepth = 64

    /// The inspected text of `value`.
    static func inspect(_ value: LiquidValue) -> String {
        var text = ""
        append(value, to: &text, depth: 0)
        return text
    }

    private static func append(_ value: LiquidValue, to text: inout String, depth: Int) {
        guard depth < maxDepth else {
            text += "..."
            return
        }
        switch value.resolvedForOutput {
        case .null, .drop: text += "nil"
        case .string(let string), .safe(let string): appendQuoted(string, to: &text)
        case .array(let elements): appendArray(elements, to: &text, depth: depth)
        case .object(let object): appendObject(object, to: &text, depth: depth)
        case let scalar: text += scalar.outputText
        }
    }

    private static func appendArray(_ elements: [LiquidValue], to text: inout String, depth: Int) {
        text += "["
        for (position, element) in elements.enumerated() {
            text += position == 0 ? "" : ", "
            append(element, to: &text, depth: depth + 1)
        }
        text += "]"
    }

    private static func appendObject(_ object: LiquidObject, to text: inout String, depth: Int) {
        text += "{"
        for (position, pair) in object.enumerated() {
            text += position == 0 ? "" : ", "
            appendQuoted(pair.key, to: &text)
            text += "=>"
            append(pair.value, to: &text, depth: depth + 1)
        }
        text += "}"
    }

    private static func appendQuoted(_ string: String, to text: inout String) {
        text += "\""
        for scalar in string.unicodeScalars {
            switch scalar {
            case "\"": text += "\\\""
            case "\\": text += "\\\\"
            case "\n": text += "\\n"
            case "\t": text += "\\t"
            default: text.unicodeScalars.append(scalar)
            }
        }
        text += "\""
    }
}
