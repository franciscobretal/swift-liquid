extension LiquidValue {
    /// Whether two values are equal in a Liquid condition, as Ruby's `==` decides it in Shopify Liquid, comparing at
    /// most ``defaultTraversalBudget`` elements.
    ///
    /// Unlike the synthesized `==`, numbers compare by value across ``int(_:)`` and ``double(_:)`` (`1 == 1.0`),
    /// exactly, as Ruby compares an Integer with a Float; ``string(_:)`` and ``safe(_:)`` compare by text, a drop
    /// compares as the value its `toLiquid()` returns, and arrays and objects compare element by element with these
    /// rules. Arrays and objects nested deeper than ``maxTraversalDepth`` are not equal.
    package func liquidEquals(_ other: LiquidValue) -> Bool {
        var budget = Self.defaultTraversalBudget
        return liquidEquals(other, budget: &budget)
    }

    /// Whether two values are equal, as ``liquidEquals(_:)`` decides it, spending `budget`: a point for each element
    /// compared and one for each KiB of text. When the budget runs out the values are not equal and `budget` is
    /// negative, so a caller that charges for the work can tell the comparison was cut short.
    package func liquidEquals(_ other: LiquidValue, budget: inout Int) -> Bool {
        equals(other, depth: 0, budget: &budget)
    }

    private func equals(_ other: LiquidValue, depth: Int, budget: inout Int) -> Bool {
        budget -= 1
        guard budget >= 0, depth < Self.maxTraversalDepth else {
            return false
        }
        switch (resolvedForOutput, other.resolvedForOutput) {
        case (let left, let right) where left.isNumber && right.isNumber:
            return left.numericOrder(comparedTo: right) == .same
        case (.string(let left), .string(let right)), (.string(let left), .safe(let right)),
            (.safe(let left), .string(let right)), (.safe(let left), .safe(let right)):
            budget -= Self.kibibytes(min(left.utf8.count, right.utf8.count))
            return budget >= 0 && left == right
        case (.array(let left), .array(let right)):
            guard left.count == right.count else {
                return false
            }
            return zip(left, right).allSatisfy { $0.equals($1, depth: depth + 1, budget: &budget) }
        case (.object(let left), .object(let right)):
            guard left.count == right.count else {
                return false
            }
            return left.allSatisfy { right[$0.key]?.equals($0.value, depth: depth + 1, budget: &budget) ?? false }
        case (let left, let right):
            return left == right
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

    /// Whether `self` contains `element`, as Liquid's `contains` decides it, spending at most
    /// ``defaultTraversalBudget``: see ``liquidContains(_:budget:)``.
    package func liquidContains(_ element: LiquidValue) -> Bool {
        var budget = Self.defaultTraversalBudget
        return liquidContains(element, budget: &budget)
    }

    /// Whether `self` contains `element`, as Liquid's `contains` decides it: a substring of a string (the element is
    /// converted to text as Ruby's `to_s` converts it, so an array or a hash as Ruby inspects it), an element of an
    /// array, a key of an object, or an integer of a range. Anything else, and a `nil` or `false` element, contains
    /// nothing.
    ///
    /// It spends `budget` as ``liquidEquals(_:budget:)`` does, a point per KiB of the string searched; when the budget
    /// runs out the answer is `false` and `budget` is negative.
    package func liquidContains(_ element: LiquidValue, budget: inout Int) -> Bool {
        guard element.isTruthy else {
            return false
        }
        switch resolvedForOutput {
        case .string(let text), .safe(let text):
            budget -= 1 + Self.kibibytes(text.utf8.count)
            guard budget >= 0, let needle = element.rubyString(budget: &budget) else {
                return false
            }
            return ByteSearch.contains(text, needle)
        case .array(let elements):
            return elements.contains { budget >= 0 && $0.liquidEquals(element, budget: &budget) }
        case .object(let object):
            return element.stringValue.map { object[$0] != nil } ?? false
        case .range(let range):
            return range.containsNumber(element.resolvedForOutput)
        default:
            return false
        }
    }

    /// The value as Ruby's `to_s` writes it: an array or a hash inspected, anything else as it is output. `nil` when
    /// the budget runs out or the value nests too deeply.
    private func rubyString(budget: inout Int) -> String? {
        if let piece = outputPiece {
            return piece.text
        }
        var text = ""
        var remaining = budget
        defer { budget = remaining }
        do {
            try RubyInspection.write(self, visit: { try Self.spend(&remaining) }) { text += $0 }
        } catch {
            remaining = -1
            return nil
        }
        return text
    }

    /// Orders two values for `<`, `>`, `<=` and `>=`: numbers by value, exactly across integers and doubles, and
    /// strings by their UTF-8 bytes.
    ///
    /// - Returns: The order, or `nil` when one side cannot be ordered at all (`nil`, booleans, arrays, objects),
    ///   which makes the comparison false, as in Shopify.
    /// - Throws: ``ComparisonFailure`` when a number is compared with a string, worded as Ruby words it.
    package func liquidOrder(comparedTo other: LiquidValue) throws -> Order? {
        let left = resolvedForOutput
        let right = other.resolvedForOutput
        if left.isNumber, right.isNumber {
            return left.numericOrder(comparedTo: right)
        }
        if let leftText = left.textValue, let rightText = right.textValue {
            return Order(bytesOf: leftText, rightText)
        }
        if left.isNumber, right.textValue != nil {
            let type = if case .double = left { "Float" } else { "Integer" }
            throw ComparisonFailure(message: "comparison of \(type) with String failed")
        }
        if left.textValue != nil, right.isNumber {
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

        init<Number: Comparable>(_ left: Number, _ right: Number) {
            self = left < right ? .ascending : (left == right ? .same : .descending)
        }

        init<Bytes: Sequence<UInt8>>(bytesOf left: Bytes, _ right: Bytes) {
            guard !left.elementsEqual(right) else {
                self = .same
                return
            }
            self = left.lexicographicallyPrecedes(right) ? .ascending : .descending
        }
    }

    /// The whole KiB in `bytes`: the unit in which work on text is charged.
    package static func kibibytes(_ bytes: Int) -> Int {
        bytes >> 10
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
