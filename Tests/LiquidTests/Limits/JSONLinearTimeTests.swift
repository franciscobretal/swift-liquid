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
    // A breach is measured again up to this many times: load from tests running beside it can slow one measurement.
    private static let attempts = 6

    /// `prefix`, then `unit` repeated to about `bytes` bytes, then `suffix`.
    private static func document(_ prefix: String, _ unit: String, _ suffix: String, bytes: Int) -> [UInt8] {
        Array((prefix + String(repeating: unit, count: bytes / unit.utf8.count) + suffix).utf8)
    }

    /// An object of about `bytes` bytes with distinct keys.
    private static func keyedObject(bytes: Int) -> [UInt8] {
        Array(("{" + (0..<(bytes / 16)).map { "\"key\($0)\":\($0)" }.joined(separator: ",") + "}").utf8)
    }

    @Test(arguments: [
        ("[", "1,", "1]"), ("[", "-12.5e-3,", "0]"), ("[", "\"text\",", "0]"), ("[", "[[{}]],", "0]"),
        ("\"", "\\u00e9\\ud83d\\ude00\\n", "\""), ("\"", "é日😀", "\""), ("", " ", "1"),
        ("{", "\"k\":1,", "\"k\":2}"), ("[", "{\"a\":1,\"b\":2},", "0]"), ("1", "0", ""), ("0.", "0", "1"),
        ("1.", "5", "e5"), ("[", "123456789012345678901234567890,", "0]"), ("0.", "1", ""), ("1e-", "1", ""),
    ])
    func validDocuments(prefix: String, unit: String, suffix: String) {
        expectLinear("\(prefix)\(unit)…") { Self.document(prefix, unit, suffix, bytes: $0) }
        #expect(JSONHarness.error(Self.document(prefix, unit, suffix, bytes: 64)) == nil)
    }

    @Test func manyDistinctKeys() {
        expectLinear("distinct keys", Self.keyedObject)
    }

    /// Documents that fail only at their end, after reading everything before it.
    @Test(arguments: [("[", "1,", "]"), ("\"", "a", ""), ("[", "\"\\n\",", "x"), ("", " ", ""), ("", "\n", "x")])
    func invalidDocuments(prefix: String, unit: String, suffix: String) {
        expectLinear("\(prefix)\(unit)…") { Self.document(prefix, unit, suffix, bytes: $0) }
        #expect(JSONHarness.error(Self.document(prefix, unit, suffix, bytes: 64)) != nil)
    }

    private func expectLinear(_ name: String, _ make: @escaping (Int) -> [UInt8]) {
        let growth = Scaling.leastGrowth(attempts: Self.attempts, below: Self.maxGrowth) {
            Scaling.growth(base: Self.base) { size in
                let document = make(size)
                return { _ = try? LiquidValue(json: document) }
            }
        }
        #expect(growth < Self.maxGrowth, "\(name) grew \(growth)×")
    }
}
