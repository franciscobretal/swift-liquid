import Liquid

/// Values read from the fuzzer's bytes for filter inputs and arguments: every kind of value, extreme numbers, text
/// that dates and numbers parse, and strings and arrays of up to about a million bytes or elements.
struct GeneratedValues {
    private var input: FuzzInput

    init(_ bytes: [UInt8]) {
        input = FuzzInput(bytes)
    }

    /// A count from 0 to `bound`, read from the next byte.
    mutating func count(upTo bound: Int) -> Int {
        Int(input.byte()) % (bound + 1)
    }

    /// The next value.
    mutating func next(depth: Int = 0) -> LiquidValue {
        switch input.byte() % (depth > 3 ? 8 : 12) {
        case 0: return input.pick(HostileData.pool)
        case 1: return number()
        case 2: return .string(text())
        case 3: return input.pick(Self.texts)
        case 4: return .safe(text())
        case 5: return .string(String(repeating: text(), count: hugeCount()))
        case 6: return .range(LiquidRange(Int(truncatingIfNeeded: integer()), Int(truncatingIfNeeded: integer())))
        case 7: return .bool(input.flag())
        case 8: return .array((0..<count(upTo: 5)).map { _ in next(depth: depth + 1) })
        case 9: return .array(Array(repeating: next(depth: depth + 1), count: hugeCount()))
        case 10: return .object(LiquidObject((0..<count(upTo: 4)).map { _ in (text(), next(depth: depth + 1)) }))
        default: return .null
        }
    }

    private mutating func hugeCount() -> Int {
        1 << (Int(input.byte()) % 21)
    }

    private mutating func integer() -> UInt64 {
        input.take(8).reduce(0) { $0 << 8 | UInt64($1) }
    }

    private mutating func number() -> LiquidValue {
        switch input.byte() % 4 {
        case 0: return .int(Int(truncatingIfNeeded: integer()))
        case 1: return .double(Double(bitPattern: integer()))
        case 2: return input.pick(Self.numbers)
        default: return .int(Int(input.byte()) - 128)
        }
    }

    private mutating func text() -> String {
        String(decoding: input.take(Int(input.byte()) % 24), as: UTF8.self)
    }

    private static let numbers: [LiquidValue] = [
        0, 1, -1, 2, 7, 50, -50, .int(.max), .int(.min), .int(.max - 1), .int(.min + 1), 0.0, -0.0, 0.5, -2.5, 1e16,
        1e-5, 1e300, -1e300, 9.3e18, .double(.nan), .double(.infinity), .double(-.infinity), 1_700_000_000,
    ]

    private static let texts: [LiquidValue] = [
        "%Y %z %s %j %G %c %-d %^a %10N", "now", "today", "2016-03-14 10:15 +05:30", "1e309", "-0", " 7 ", "0x1f",
        "<a href=\"x\">&amp;</a>", "a,b,,c", "%", "%%", "%E", "a\u{301}é😀", "9223372036854775808", "1.5e-400", ".5",
    ]

    /// What a value counts against ``LiquidLimits/maxAssignBytes``, as the library counts it: the UTF-8 bytes of a
    /// string, and for an array or object one value's memory per element.
    static func cost(of value: LiquidValue) -> Int {
        let stride = MemoryLayout<LiquidValue>.stride
        switch value {
        case .string(let text), .safe(let text): return text.utf8.count
        case .array(let elements): return elements.count.multipliedReportingOverflow(by: stride).partialValue
        case .object(let object): return object.count.multipliedReportingOverflow(by: stride).partialValue
        default: return 0
        }
    }

    /// What comparing two values found: the same, different, or unknown once ``maxComparisons`` values were compared.
    enum Comparison {
        case same, different, unknown
    }

    /// Whether `needle` is `haystack` or one of the values it holds, a few levels down, or unknown when that takes
    /// more than ``maxComparisons`` comparisons to tell.
    static func contains(_ haystack: LiquidValue, _ needle: LiquidValue) -> Comparison {
        var remaining = maxComparisons
        return contains(haystack, needle, depth: 0, &remaining)
    }

    private static func contains(
        _ haystack: LiquidValue, _ needle: LiquidValue, depth: Int, _ remaining: inout Int
    ) -> Comparison {
        let comparison = compare(haystack, needle, &remaining)
        guard comparison == .different, depth < 6 else {
            return comparison
        }
        let children: [LiquidValue]
        switch haystack {
        case .array(let elements): children = elements
        case .object(let object): children = object.values
        case .drop(let drop): children = drop.base.toLiquid().map { [$0] } ?? []
        default: children = []
        }
        var result = Comparison.different
        for child in children {
            switch contains(child, needle, depth: depth + 1, &remaining) {
            case .same: return .same
            case .unknown: result = .unknown
            case .different: continue
            }
        }
        return result
    }

    /// Whether two values are equal, counting NaN as equal to itself, as a value returned unchanged is.
    ///
    /// The generated values share their elements, so walking one can visit billions of values that take little
    /// memory: arrays that share their storage are the same without a walk, and past ``maxComparisons`` values the
    /// answer is unknown.
    static func compare(_ lhs: LiquidValue, _ rhs: LiquidValue) -> Comparison {
        var remaining = maxComparisons
        return compare(lhs, rhs, &remaining)
    }

    /// How many values ``compare(_:_:)`` compares before it gives up.
    static let maxComparisons = 1 << 20

    private static func compare(_ lhs: LiquidValue, _ rhs: LiquidValue, _ remaining: inout Int) -> Comparison {
        remaining -= 1
        guard remaining > 0 else {
            return .unknown
        }
        switch (lhs, rhs) {
        case (.double(let left), .double(let right)):
            return left == right || (left.isNaN && right.isNaN) ? .same : .different
        case (.array(let left), .array(let right)):
            guard left.count == right.count else {
                return .different
            }
            if sharesStorage(left, right) {
                return .same
            }
            return all(zip(left, right).lazy.map { ($0, $1) }, &remaining)
        case (.object(let left), .object(let right)):
            guard left.count == right.count else {
                return .different
            }
            var pairs: [(LiquidValue, LiquidValue)] = []
            for pair in left {
                guard let other = right[pair.key] else {
                    return .different
                }
                pairs.append((pair.value, other))
            }
            return all(pairs, &remaining)
        default: return lhs == rhs ? .same : .different
        }
    }

    private static func all<Pairs: Sequence>(_ pairs: Pairs, _ remaining: inout Int) -> Comparison
    where Pairs.Element == (LiquidValue, LiquidValue) {
        var result = Comparison.same
        for (left, right) in pairs {
            switch compare(left, right, &remaining) {
            case .different: return .different
            case .unknown: result = .unknown
            case .same: continue
            }
        }
        return result
    }

    /// Whether two arrays are one buffer: a value returned unchanged, or an element repeated by reference.
    private static func sharesStorage(_ left: [LiquidValue], _ right: [LiquidValue]) -> Bool {
        left.withUnsafeBufferPointer { leftBuffer in
            right.withUnsafeBufferPointer { $0.baseAddress == leftBuffer.baseAddress }
        }
    }
}
