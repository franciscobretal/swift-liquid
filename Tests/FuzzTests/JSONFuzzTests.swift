import Foundation
import Liquid
import LiquidTestSupport
import Testing

/// Random and mutated JSON never crashes the reader, fails only with a `LiquidJSONError`, reads the same way twice,
/// and agrees with `JSONDecoder` on every document both accept, apart from key order and how numbers are typed.
@Suite("JSON fuzzing")
struct JSONFuzzTests {
    /// What reading produced: the value, or the error.
    private func read(_ bytes: [UInt8]) -> Result<LiquidValue, LiquidJSONError> {
        do throws(LiquidJSONError) {
            return .success(try LiquidValue(json: bytes))
        } catch {
            #expect(error.offset >= 0 && error.offset <= bytes.count)
            #expect(error.line >= 1 && error.column >= 1)
            return .failure(error)
        }
    }

    /// Reading is deterministic; a document the reader accepts, `JSONDecoder` accepts too, with an equivalent value.
    @discardableResult
    private func checkProperties(_ bytes: [UInt8]) -> Result<LiquidValue, LiquidJSONError> {
        let first = read(bytes)
        #expect(read(bytes) == first, "reading is deterministic")
        guard case .success(let value) = first else {
            return first
        }
        let text = String(decoding: bytes, as: UTF8.self)
        guard let decoded = try? JSONDecoder().decode(LiquidValue.self, from: Data(bytes)) else {
            Issue.record("JSONDecoder rejects a document the reader accepts: \(text)")
            return first
        }
        #expect(Self.equivalent(value, decoded), "\(text)")
        return first
    }

    /// Whether two values are equal, comparing numbers by value: `JSONDecoder` reads `1.0` as an integer.
    static func equivalent(_ lhs: LiquidValue, _ rhs: LiquidValue) -> Bool {
        switch (lhs, rhs) {
        case (.array(let left), .array(let right)):
            return left.count == right.count && zip(left, right).allSatisfy { equivalent($0, $1) }
        case (.object(let left), .object(let right)):
            return left.count == right.count
                && left.allSatisfy { pair in
                    right[pair.key].map { equivalent(pair.value, $0) } ?? false
                }
        default:
            guard let left = number(lhs), let right = number(rhs) else {
                return lhs == rhs
            }
            return left == right
        }
    }

    private static func number(_ value: LiquidValue) -> Double? {
        switch value {
        case .int(let integer): Double(integer)
        case .double(let double): double
        default: nil
        }
    }

    @Test(arguments: 0..<8)
    func randomDocuments(batch: UInt64) {
        var generator = SplitMix64(seed: 0x15_0A + batch)
        for _ in 0..<400 {
            let document = Array(RandomJSON.document(&generator).utf8)
            let outcome = checkProperties(document)
            #expect((try? outcome.get()) != nil, "a generated document failed to read: \(outcome)")
        }
    }

    @Test(arguments: 0..<8)
    func mutatedDocuments(batch: UInt64) {
        var generator = SplitMix64(seed: 0xB17E + batch)
        for _ in 0..<600 {
            let document = Array(RandomJSON.document(&generator).utf8)
            checkProperties(RandomJSON.mutate(document, &generator))
        }
    }

    @Test(arguments: 0..<4)
    func randomBytes(batch: UInt64) {
        var generator = SplitMix64(seed: 0xB7E5 + batch)
        for _ in 0..<500 {
            let length = Int(generator.next() % 24)
            let bytes = (0..<length).map { _ in
                RandomJSON.mutations[Int(generator.next() % UInt64(RandomJSON.mutations.count))]
            }
            checkProperties(bytes)
        }
    }

    /// A value written back out in its own key order reads back with that order.
    @Test(arguments: 0..<4)
    func objectsReadBackInTheirOrder(batch: UInt64) throws {
        var generator = SplitMix64(seed: 0x0D3E + batch)
        for _ in 0..<200 {
            let value = try LiquidValue(json: RandomJSON.object(&generator, depth: 0))
            let text = Self.write(value)
            #expect(Self.keyOrder(try LiquidValue(json: text)) == Self.keyOrder(value), "\(text)")
        }
    }

    /// Every object's keys, depth first, in order.
    private static func keyOrder(_ value: LiquidValue) -> [String] {
        switch value {
        case .object(let object): object.flatMap { [$0.key] + keyOrder($0.value) }
        case .array(let elements): elements.flatMap(keyOrder)
        default: []
        }
    }

    private static func write(_ value: LiquidValue) -> String {
        switch value {
        case .object(let object):
            "{" + object.map { quote($0.key) + ":" + write($0.value) }.joined(separator: ",") + "}"
        case .array(let elements): "[" + elements.map(write).joined(separator: ",") + "]"
        case .string(let text): quote(text)
        case .int(let integer): "\(integer)"
        case .double(let double): "\(double)"
        case .bool(let bool): "\(bool)"
        default: "null"
        }
    }

    private static func quote(_ text: String) -> String {
        let data = (try? JSONEncoder().encode(text)) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }
}
