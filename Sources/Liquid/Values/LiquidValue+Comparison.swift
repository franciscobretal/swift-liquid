extension LiquidValue {
    /// Whether two values are equal in a Liquid condition, as Ruby's `==` decides it in Shopify Liquid.
    ///
    /// Unlike the synthesized `==`, numbers compare by value across ``int(_:)`` and ``double(_:)`` (`1 == 1.0`),
    /// ``string(_:)`` and ``safe(_:)`` compare by text, a drop compares as the value its `toLiquid()` returns, and
    /// arrays and objects compare element by element with these rules.
    package func liquidEquals(_ other: LiquidValue) -> Bool {
        switch (resolvedForOutput, other.resolvedForOutput) {
        case (.int(let left), .int(let right)): left == right
        case (.int(let left), .double(let right)): Double(left) == right
        case (.double(let left), .int(let right)): left == Double(right)
        case (.double(let left), .double(let right)): left == right
        case (.string(let left), .string(let right)), (.string(let left), .safe(let right)),
            (.safe(let left), .string(let right)), (.safe(let left), .safe(let right)):
            left == right
        case (.array(let left), .array(let right)):
            left.count == right.count && zip(left, right).allSatisfy { $0.liquidEquals($1) }
        case (.object(let left), .object(let right)):
            left.count == right.count && left.allSatisfy { right[$0.key]?.liquidEquals($0.value) ?? false }
        case (let left, let right): left == right
        }
    }

    /// Whether the value equals the `empty` literal: an empty string, array or object.
    package var isLiquidEmpty: Bool {
        switch resolvedForOutput {
        case .string(let text), .safe(let text): text.isEmpty
        case .array(let elements): elements.isEmpty
        case .object(let object): object.isEmpty
        default: false
        }
    }

    /// Whether the value equals the `blank` literal: `nil`, `false`, a string of nothing but whitespace, or an empty
    /// array or object.
    package var isLiquidBlank: Bool {
        switch resolvedForOutput {
        case .null, .bool(false): true
        case .string(let text), .safe(let text): text.utf8.allSatisfy(ASCII.isWhitespace)
        default: isLiquidEmpty
        }
    }

    /// Whether `self` contains `element`, as Liquid's `contains` decides it: a substring of a string (the element is
    /// converted to text), an element of an array, a key of an object, or an integer of a range. Anything else,
    /// and a `nil` or `false` element, contains nothing.
    package func liquidContains(_ element: LiquidValue) -> Bool {
        guard element.isTruthy else {
            return false
        }
        switch resolvedForOutput {
        case .string(let text), .safe(let text): return ByteSearch.contains(text, element.outputText)
        case .array(let elements): return elements.contains { $0.liquidEquals(element) }
        case .object(let object): return element.stringValue.map { object[$0] != nil } ?? false
        case .range(let range): return range.containsNumber(element.resolvedForOutput)
        default: return false
        }
    }

    /// Orders two values for `<`, `>`, `<=` and `>=`: numbers by value and strings by their UTF-8 bytes.
    ///
    /// - Returns: The order, or `nil` when one side cannot be ordered at all (`nil`, booleans, arrays, objects),
    ///   which makes the comparison false, as in Shopify.
    /// - Throws: ``LiquidError/Kind/argument`` when a number is compared with a string, worded as Ruby words it.
    package func liquidOrder(comparedTo other: LiquidValue) throws -> Order? {
        let left = resolvedForOutput
        let right = other.resolvedForOutput
        if let leftNumber = left.number, let rightNumber = right.number {
            return Order(leftNumber, rightNumber)
        }
        if let leftText = left.textValue, let rightText = right.textValue {
            return Order(bytesOf: leftText, rightText)
        }
        if left.number != nil, right.textValue != nil {
            throw ComparisonFailure(message: "comparison of Integer with String failed")
        }
        if left.textValue != nil, right.number != nil {
            throw ComparisonFailure(message: "comparison of String with \(right.outputText) failed")
        }
        return nil
    }

    /// The result of ordering two values.
    package enum Order {
        /// The left value comes first.
        case ascending
        /// The values are equal.
        case same
        /// The right value comes first.
        case descending

        init(_ left: Double, _ right: Double) {
            self = left < right ? .ascending : (left == right ? .same : .descending)
        }

        init(bytesOf left: String.UTF8View, _ right: String.UTF8View) {
            guard !left.elementsEqual(right) else {
                self = .same
                return
            }
            self = left.lexicographicallyPrecedes(right) ? .ascending : .descending
        }
    }

    /// The value as a `Double` when it is a number.
    var number: Double? {
        switch self {
        case .int(let value): Double(value)
        case .double(let value): value.isNaN ? nil : value
        default: nil
        }
    }

    private var textValue: String.UTF8View? {
        switch self {
        case .string(let text), .safe(let text): text.utf8
        default: nil
        }
    }

    /// The text of a string or safe string.
    var stringValue: String? {
        switch self {
        case .string(let text), .safe(let text): text
        default: nil
        }
    }
}
