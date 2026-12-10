extension LiquidValue {
    /// Whether two values are equal in a Liquid condition, as Ruby's `==` decides it in Shopify Liquid, comparing at
    /// most ``defaultTraversalBudget`` elements.
    ///
    /// Unlike the synthesized `==`, numbers compare by value across ``int(_:)`` and ``double(_:)`` (`1 == 1.0`),
    /// exactly, as Ruby compares an Integer with a Float; ``string(_:)`` and ``safe(_:)`` compare by their UTF-8
    /// bytes, as Ruby does, so `"é"` precomposed does not equal `"é"` decomposed; a drop compares as the value its
    /// `toLiquid()` returns, and arrays and objects compare element by element with these rules.
    ///
    /// - Throws: ``ValueTraversalFailure/tooDeep`` when the comparison reaches values nested deeper than
    ///   ``maxTraversalDepth``.
    package func liquidEquals(_ other: LiquidValue) throws -> Bool {
        var budget = Self.defaultTraversalBudget
        return try liquidEquals(other, budget: &budget)
    }

    /// Whether two values are equal, as ``liquidEquals(_:)`` decides it, spending `budget`: a point for each element
    /// compared and ``textCost(_:)`` for text. When the budget runs out the values are not equal and `budget` is
    /// negative, so a caller that charges for the work can tell the comparison was cut short.
    ///
    /// - Throws: ``ValueTraversalFailure/tooDeep`` when the comparison reaches values nested deeper than
    ///   ``maxTraversalDepth``.
    package func liquidEquals(_ other: LiquidValue, budget: inout Int) throws -> Bool {
        try equals(other, depth: 0, budget: &budget)
    }

    private func equals(_ other: LiquidValue, depth: Int, budget: inout Int) throws -> Bool {
        guard depth < Self.maxTraversalDepth else {
            throw ValueTraversalFailure.tooDeep
        }
        budget -= 1
        guard budget >= 0 else {
            return false
        }
        switch (resolvedForOutput, other.resolvedForOutput) {
        case (let left, let right) where left.isNumber && right.isNumber:
            return left.numericOrder(comparedTo: right) == .same
        case (.string(let left), .string(let right)), (.string(let left), .safe(let right)),
            (.safe(let left), .string(let right)), (.safe(let left), .safe(let right)):
            return Self.bytesEqual(left, right, budget: &budget)
        case (.array(let left), .array(let right)):
            return try Self.elementsEqual(left, right, depth: depth, budget: &budget)
        case (.object(let left), .object(let right)):
            return try Self.pairsEqual(left, right, depth: depth, budget: &budget)
        case (let left, let right):
            return left == right
        }
    }

    /// Whether two strings hold the same UTF-8 bytes. Strings of different lengths differ at no cost; equal lengths
    /// are charged before they are compared.
    private static func bytesEqual(_ left: String, _ right: String, budget: inout Int) -> Bool {
        guard left.utf8.count == right.utf8.count else {
            return false
        }
        budget -= textCost(left.utf8.count)
        return budget >= 0 && left.utf8.elementsEqual(right.utf8)
    }

    private static func elementsEqual(
        _ left: [LiquidValue], _ right: [LiquidValue], depth: Int, budget: inout Int
    ) throws -> Bool {
        guard left.count == right.count else {
            return false
        }
        for (leftElement, rightElement) in zip(left, right) {
            guard try leftElement.equals(rightElement, depth: depth + 1, budget: &budget) else {
                return false
            }
        }
        return true
    }

    private static func pairsEqual(
        _ left: LiquidObject, _ right: LiquidObject, depth: Int, budget: inout Int
    ) throws -> Bool {
        guard left.count == right.count else {
            return false
        }
        for pair in left {
            guard let other = right[pair.key], try pair.value.equals(other, depth: depth + 1, budget: &budget) else {
                return false
            }
        }
        return true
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
    ///
    /// - Throws: ``ValueTraversalFailure/tooDeep`` when the search reaches values nested deeper than
    ///   ``maxTraversalDepth``.
    package func liquidContains(_ element: LiquidValue) throws -> Bool {
        var budget = Self.defaultTraversalBudget
        return try liquidContains(element, budget: &budget)
    }

    /// Whether `self` contains `element`, as Liquid's `contains` decides it: a substring of a string (the element is
    /// converted to text as Ruby's `to_s` converts it, so an array or a hash as Ruby inspects it), an element of an
    /// array, a key of an object, or an integer of a range. Anything else, and a `nil` or `false` element, contains
    /// nothing.
    ///
    /// It spends `budget` as ``liquidEquals(_:budget:)`` does, and ``textCost(_:)`` of both strings for a substring
    /// search; when the budget runs out the answer is `false` and `budget` is negative.
    ///
    /// - Throws: ``ValueTraversalFailure/tooDeep`` when the search reaches values nested deeper than
    ///   ``maxTraversalDepth``.
    package func liquidContains(_ element: LiquidValue, budget: inout Int) throws -> Bool {
        guard element.isTruthy else {
            return false
        }
        switch resolvedForOutput {
        case .string(let text), .safe(let text):
            return try Self.search(text, for: element, budget: &budget)
        case .array(let elements):
            for candidate in elements where budget >= 0 {
                if try candidate.liquidEquals(element, budget: &budget) {
                    return true
                }
            }
            return false
        case .object(let object):
            guard let key = element.stringValue else {
                return false
            }
            budget -= Self.textCost(key.utf8.count)
            return budget >= 0 && object[key] != nil
        case .range(let range):
            return range.containsNumber(element.resolvedForOutput)
        default:
            return false
        }
    }

    /// Whether `text` contains `element` as Ruby's `to_s` writes it, charged for both strings before the search.
    private static func search(_ text: String, for element: LiquidValue, budget: inout Int) throws -> Bool {
        budget -= 1
        guard budget >= 0, let needle = try element.rubyString(budget: &budget) else {
            return false
        }
        budget -= textCost(text.utf8.count) + textCost(needle.utf8.count)
        return budget >= 0 && ByteSearch.contains(text, needle)
    }

    /// The value as Ruby's `to_s` writes it: an array or a hash inspected, anything else as it is output. `nil` when
    /// the budget runs out, which leaves it negative.
    ///
    /// - Throws: ``ValueTraversalFailure/tooDeep`` when the value nests too deeply to inspect.
    private func rubyString(budget: inout Int) throws -> String? {
        if let piece = outputPiece {
            return piece.text
        }
        var text = ""
        var remaining = budget
        defer { budget = remaining }
        do {
            try RubyInspection.write(self, visit: { try Self.spend(&remaining) }) { text += $0 }
        } catch let failure as ValueTraversalFailure where failure == .tooDeep {
            throw failure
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

        /// Orders two byte sequences lexicographically, in one pass.
        init<Bytes: Sequence<UInt8>>(bytesOf left: Bytes, _ right: Bytes) {
            var leftBytes = left.makeIterator()
            var rightBytes = right.makeIterator()
            while let leftByte = leftBytes.next() {
                guard let rightByte = rightBytes.next() else {
                    self = .descending
                    return
                }
                if leftByte != rightByte {
                    self = leftByte < rightByte ? .ascending : .descending
                    return
                }
            }
            self = rightBytes.next() == nil ? .same : .ascending
        }
    }

    /// How many bytes of text one point of render score pays for, measured so that a point of work on text takes
    /// about as long as a point for a node: comparing, searching, measuring or writing text costs one point per
    /// this many bytes.
    package static let textBytesPerPoint = 32

    /// The render score charged for working through `bytes` bytes of text.
    package static func textCost(_ bytes: Int) -> Int {
        bytes / textBytesPerPoint
    }

    /// How many bytes of an array's or object's inspection one point pays for: inspection writes its text a
    /// character at a time, several times slower than copying text.
    package static let inspectionBytesPerPoint = 4

    /// The render score charged for writing `bytes` bytes of inspection, wherever a collection is read as text.
    package static func inspectionCost(_ bytes: Int) -> Int {
        bytes / inspectionBytesPerPoint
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
