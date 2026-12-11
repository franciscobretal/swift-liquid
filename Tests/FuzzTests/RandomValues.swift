import Liquid
import LiquidTestSupport

/// Builds random Liquid values that reach the edges of the standard filters: extreme numbers, markup, entities,
/// dates, Base64 and URL text, nesting, ranges and drops.
enum RandomValues {
    static let fragments = [
        "", " ", "\n", "\r\n", "\t", "a", "Hello", "é", "日本", "ß", "ǆ", "\u{0}", "<", ">", "&", "&amp;", "&#39;",
        "&#x27;", "<script>", "</script>", "<!--", "-->", "<style", "</style>", "<b>", "\"", "'", "%", "%2", "%41",
        "%ZZ", "%FF", "+", "=", "==", "YWI=", "Pz4_", "/", "-", "_", ".", ",", ":", "0", "1", "-1", "12", "2016",
        "2016-03-14", "10:15", ":30", "T", "Z", "UTC", "+05:30", "-0800", "pm", "am", "March", "Mar", "Sept", "14th",
        "now", "today", "%Y", "%-d", "%_5m", "%^a", "%#p", "%::z", "%3N", "%99999Y", "%c", "%v", "%E", "%%", "1.5",
        "0x1F", "0b2", "1_000", "99999999999999999999", "title", "price", "to_liquid", "allow_false", "\u{FFFD}",
    ]

    static let numbers: [LiquidValue] = [
        0, 1, -1, 2, 3, 7, 15, 50, -50, 1_000, .int(Int.max), .int(Int.min), .int(Int.max - 1), .int(Int.min + 1),
        0.0, -0.0, 0.1, 0.5, 2.5, -2.5, 1e16, 1e-5, 1e300, -1e300, 9.3e18, .double(.nan), .double(.infinity),
        .double(-.infinity), 1_700_000_000, -1_152_098_955,
    ]

    static func value(_ generator: inout SplitMix64, depth: Int = 0) -> LiquidValue {
        switch generator.next() % (depth < 3 ? 10 : 6) {
        case 0: return .null
        case 1: return .bool(generator.next() % 2 == 0)
        case 2: return numbers[Int(generator.next() % UInt64(numbers.count))]
        case 3: return .string(text(&generator))
        case 4: return .safe(text(&generator))
        case 5: return range(&generator)
        case 6: return .array((0..<Int(generator.next() % 5)).map { _ in value(&generator, depth: depth + 1) })
        case 7: return .object(object(&generator, depth: depth))
        case 8: return .drop(AnyLiquidDrop(FuzzDrop(value(&generator, depth: depth + 1))))
        default: return .string(text(&generator))
        }
    }

    static func text(_ generator: inout SplitMix64) -> String {
        (0..<Int(generator.next() % 6)).map { _ in fragments[Int(generator.next() % UInt64(fragments.count))] }
            .joined()
    }

    static func object(_ generator: inout SplitMix64, depth: Int) -> LiquidObject {
        var object = LiquidObject()
        for _ in 0..<Int(generator.next() % 4) {
            object[["title", "price", "a", "z", ""][Int(generator.next() % 5)]] = value(&generator, depth: depth + 1)
        }
        return object
    }

    static func range(_ generator: inout SplitMix64) -> LiquidValue {
        let bounds: [Int] = [0, 1, 3, 10, -5, 1_000_000_000, Int.max, Int.min]
        return .range(
            LiquidRange(
                bounds[Int(generator.next() % UInt64(bounds.count))],
                bounds[Int(generator.next() % UInt64(bounds.count))]))
    }

    /// Whether `needle` is `haystack` or held anywhere inside it.
    static func contains(_ haystack: LiquidValue, _ needle: LiquidValue, depth: Int = 0) -> Bool {
        guard haystack != needle else {
            return true
        }
        guard depth < 8 else {
            return false
        }
        switch haystack {
        case .array(let elements): return elements.contains { contains($0, needle, depth: depth + 1) }
        case .object(let object): return object.values.contains { contains($0, needle, depth: depth + 1) }
        case .drop(let drop): return drop.base.toLiquid().map { contains($0, needle, depth: depth + 1) } ?? false
        default: return false
        }
    }
}

/// A drop that stands for a random value and is also a collection and a keyed object.
final class FuzzDrop: LiquidDrop {
    let standIn: LiquidValue

    init(_ standIn: LiquidValue) {
        self.standIn = standIn
    }

    func value(for key: String) -> LiquidValue? { key == "title" ? standIn : nil }
    var liquidSize: Int? { 3 }
    var liquidElements: [LiquidValue]? { [standIn, standIn] }
    func toLiquid() -> LiquidValue? { standIn }
}
