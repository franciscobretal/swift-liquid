import Liquid

/// Filter inputs and arguments read from the fuzzer's bytes: every kind of value, extreme numbers, text that dates
/// and numbers parse, and strings and arrays of up to about a million bytes or elements.
struct FilterValues {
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

    /// Whether `needle` is `haystack` or one of the values it holds, a few levels down; `true` when that takes more
    /// than ``maxComparisons`` comparisons to tell.
    static func contains(_ haystack: LiquidValue, _ needle: LiquidValue) -> Bool {
        var remaining = maxComparisons
        return contains(haystack, needle, depth: 0, &remaining)
    }

    private static func contains(
        _ haystack: LiquidValue, _ needle: LiquidValue, depth: Int, _ remaining: inout Int
    ) -> Bool {
        guard remaining > 0, !same(haystack, needle, &remaining) else {
            return true
        }
        guard depth < 6 else {
            return false
        }
        switch haystack {
        case .array(let elements):
            return elements.contains { contains($0, needle, depth: depth + 1, &remaining) }
        case .object(let object):
            return object.values.contains { contains($0, needle, depth: depth + 1, &remaining) }
        case .drop(let drop):
            return drop.base.toLiquid().map { contains($0, needle, depth: depth + 1, &remaining) } ?? false
        default: return false
        }
    }

    /// Whether two values are equal, counting NaN as equal to itself, as a value returned unchanged is.
    ///
    /// The generated values share their elements, so walking one can visit billions of values that take little
    /// memory: past ``maxComparisons`` values, two values are taken as the same, which can only hide a finding.
    static func same(_ lhs: LiquidValue, _ rhs: LiquidValue) -> Bool {
        var remaining = maxComparisons
        return same(lhs, rhs, &remaining)
    }

    /// How many values ``same(_:_:)`` compares before it gives up.
    static let maxComparisons = 1 << 20

    private static func same(_ lhs: LiquidValue, _ rhs: LiquidValue, _ remaining: inout Int) -> Bool {
        remaining -= 1
        guard remaining > 0 else {
            return true
        }
        switch (lhs, rhs) {
        case (.double(let left), .double(let right)): return left == right || (left.isNaN && right.isNaN)
        case (.array(let left), .array(let right)):
            return left.count == right.count && zip(left, right).allSatisfy { same($0, $1, &remaining) }
        case (.object(let left), .object(let right)):
            return left.count == right.count
                && left.allSatisfy { pair in right[pair.key].map { same(pair.value, $0, &remaining) } ?? false }
        default: return lhs == rhs
        }
    }
}
