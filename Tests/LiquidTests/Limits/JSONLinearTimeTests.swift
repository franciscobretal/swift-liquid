import Liquid
import LiquidTestSupport
import Testing

/// Reading JSON takes time linear in the document's length, whatever its shape: eight times the document may take
/// at most `maxGrowth` times as long, half of what quadratic work would take. Reading is fast per byte, so the base
/// is larger than the parser's, to keep each measurement well above timer noise.
@Suite("JSON linear time")
struct JSONLinearTimeTests {
    private static let maxGrowth = 32.0
    private static let base = 128 * 1024
    private static let attempts = 3

    /// `prefix`, then `unit` repeated to about `bytes` bytes, then `suffix`.
    private static func document(_ prefix: String, _ unit: String, _ suffix: String, bytes: Int) -> [UInt8] {
        Array((prefix + String(repeating: unit, count: bytes / unit.utf8.count) + suffix).utf8)
    }

    private static func growth(_ prefix: String, _ unit: String, _ suffix: String) -> Double {
        let small = document(prefix, unit, suffix, bytes: base)
        let large = document(prefix, unit, suffix, bytes: base * 8)
        let times = Scaling.bestTimes(
            small: { _ = try? LiquidValue(json: small) },
            large: { _ = try? LiquidValue(json: large) })
        return times.large / max(times.small, .microseconds(200))
    }

    @Test(arguments: [
        ("[", "1,", "1]"), ("[", "-12.5e-3,", "0]"), ("[", "\"text\",", "0]"), ("[", "[[{}]],", "0]"),
        ("\"", "\\u00e9\\ud83d\\ude00\\n", "\""), ("\"", "é日😀", "\""), ("", " ", "1"),
        ("{", "\"k\":1,", "\"k\":2}"), ("[", "{\"a\":1,\"b\":2},", "0]"), ("1", "0", ""), ("0.", "0", "1"),
        ("1.", "5", "e5"), ("[", "123456789012345678901234567890,", "0]"),
    ])
    func validDocuments(prefix: String, unit: String, suffix: String) {
        expectLinear(prefix, unit, suffix)
        #expect(JSONHarness.error(Self.document(prefix, unit, suffix, bytes: 64)) == nil)
    }

    @Test func manyDistinctKeys() {
        let small = Self.keyedObject(count: Self.base / 16)
        let large = Self.keyedObject(count: Self.base / 2)
        let times = Scaling.bestTimes(
            small: { _ = try? LiquidValue(json: small) },
            large: { _ = try? LiquidValue(json: large) })
        #expect(times.large / max(times.small, .microseconds(200)) < Self.maxGrowth)
    }

    /// Documents that fail only at their end, after reading everything before it.
    @Test(arguments: [("[", "1,", "]"), ("\"", "a", ""), ("[", "\"\\n\",", "x"), ("", " ", "")])
    func invalidDocuments(prefix: String, unit: String, suffix: String) {
        expectLinear(prefix, unit, suffix)
        #expect(JSONHarness.error(Self.document(prefix, unit, suffix, bytes: 64)) != nil)
    }

    private static func keyedObject(count: Int) -> [UInt8] {
        Array(("{" + (0..<count).map { "\"key\($0)\":\($0)" }.joined(separator: ",") + "}").utf8)
    }

    private func expectLinear(_ prefix: String, _ unit: String, _ suffix: String) {
        // A burst of load can distort one measurement; quadratic work breaches the bound on every attempt.
        var growth = Self.growth(prefix, unit, suffix)
        for _ in 1..<Self.attempts where growth >= Self.maxGrowth {
            growth = min(growth, Self.growth(prefix, unit, suffix))
        }
        #expect(growth < Self.maxGrowth, "\(prefix)\(unit)… grew \(growth)×")
    }
}
