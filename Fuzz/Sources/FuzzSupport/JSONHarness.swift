import Foundation
import Liquid

/// Reads the input as JSON and checks what the documentation promises of the reader.
///
/// - Reading never traps, and fails only with a `LiquidJSONError` located inside the document.
/// - Reading the same bytes twice gives the same value, or the same error.
/// - The nesting cap fails a document only when it nests deeper than the cap, and a value read never nests deeper.
/// - `JSONDecoder`, through `LiquidValue`'s `Decodable` conformance, reads a document the reader accepts as an
///   equivalent value, when it accepts it. A document with a number of more than 19 digits is not given to it:
///   it traps on some of them.
public enum JSONHarness {
    /// Runs one input.
    public static func run(_ bytes: [UInt8]) {
        var input = FuzzInput(bytes)
        let maxDepth = input.pick([LiquidValue.maxSafeDecodingDepth, 0, 1, 2, 16, 100, 1_000, -1])
        let document = input.rest()
        let outcome = read(document, maxDepth: maxDepth)
        Invariant.check(outcome == read(document, maxDepth: maxDepth), "reads differently the second time")
        checkDepthCap(document, maxDepth: maxDepth, outcome)
        guard case .success(let value) = outcome else {
            return
        }
        checkDecoder(document, value)
    }

    static func read(_ bytes: [UInt8], maxDepth: Int) -> Result<LiquidValue, LiquidJSONError> {
        do throws(LiquidJSONError) {
            return .success(try LiquidValue(json: bytes, maxDepth: maxDepth))
        } catch {
            Invariant.check(error.offset >= 0 && error.offset <= bytes.count, "offset \(error.offset) out of range")
            Invariant.check(error.line >= 1 && error.column >= 1, "bad location \(error)")
            return .failure(error)
        }
    }

    private static func checkDepthCap(
        _ document: [UInt8], maxDepth: Int, _ outcome: Result<LiquidValue, LiquidJSONError>
    ) {
        let cap = min(max(0, maxDepth), LiquidValue.maxSafeDecodingDepth)
        let deepest = read(document, maxDepth: LiquidValue.maxSafeDecodingDepth)
        switch (outcome, deepest) {
        case (.success(let value), _):
            Invariant.check(depth(of: value) <= cap, "a value nested \(depth(of: value)) deep, past \(cap)")
            Invariant.check(deepest == outcome, "a higher cap reads differently")
        case (.failure(let error), .success):
            // The document's own nesting, not the value's: a key written twice keeps only its last value, which may
            // nest less than the first, which the reader still read.
            let nesting = writtenDepth(of: document)
            Invariant.check(
                error.kind == .depthExceeded && nesting > cap,
                "fails with \(error) at a cap of \(cap) a document nested \(nesting) deep")
        case (.failure(let error), .failure(let other)):
            Invariant.check(error.kind == .depthExceeded || error == other, "\(error) at the cap, \(other) above it")
        }
    }

    /// How deeply arrays and objects nest as `document` writes them, counting brackets outside strings.
    static func writtenDepth(of document: [UInt8]) -> Int {
        var (depth, deepest, inString, escaped) = (0, 0, false, false)
        for byte in document {
            if inString {
                (inString, escaped) = (escaped || byte != UInt8(ascii: "\""), !escaped && byte == UInt8(ascii: "\\"))
                continue
            }
            switch byte {
            case UInt8(ascii: "\""): inString = true
            case UInt8(ascii: "["), UInt8(ascii: "{"): depth += 1
            case UInt8(ascii: "]"), UInt8(ascii: "}"): depth -= 1
            default: break
            }
            deepest = max(deepest, depth)
        }
        return deepest
    }

    /// How deeply arrays and objects nest in `value`: 0 for a scalar.
    static func depth(of value: LiquidValue) -> Int {
        switch value {
        case .array(let elements): 1 + (elements.map(depth(of:)).max() ?? 0)
        case .object(let object): 1 + (object.map { depth(of: $0.value) }.max() ?? 0)
        default: 0
        }
    }

    /// The longest run of digits `JSONDecoder` is given. It reads numbers with the system's `strtod` or the standard
    /// library's `Double(_:)`, and both trap on some numbers of 58 or more digits, which the reader must read and
    /// does; no number of 19 digits or fewer reaches the division that traps.
    static let maxDecoderDigits = 19

    /// Whether `document` holds more than ``maxDecoderDigits`` digits in a row, a decimal point aside.
    static func hasLongNumber(_ document: [UInt8]) -> Bool {
        var run = 0
        for byte in document where byte != UInt8(ascii: ".") {
            run = byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9") ? run + 1 : 0
            if run > maxDecoderDigits {
                return true
            }
        }
        return false
    }

    private static func checkDecoder(_ document: [UInt8], _ value: LiquidValue) {
        guard !hasLongNumber(document) else {
            return
        }
        guard let decoded = try? JSONDecoder().decode(LiquidValue.self, from: Data(document)) else {
            return
        }
        let repeats = RepeatedStrings(document)
        Invariant.check(equivalent(value, decoded, repeats: repeats), "JSONDecoder reads another value")
    }

    /// Whether two values are equal, comparing numbers by value, since a writer may write `1.0` as `1`, and within
    /// a unit in the last place, since `JSONDecoder` reads an integral float such as `1e16` as an integer.
    ///
    /// A key written twice in one object is the last value's in the reader, as in Ruby, and may be the first's in
    /// `JSONDecoder`, so the values of a key `repeats` says may be written twice are not compared.
    static func equivalent(_ lhs: LiquidValue, _ rhs: LiquidValue, repeats: RepeatedStrings = .none) -> Bool {
        switch (lhs, rhs) {
        case (.array(let left), .array(let right)):
            return left.count == right.count && zip(left, right).allSatisfy { equivalent($0, $1, repeats: repeats) }
        case (.object(let left), .object(let right)):
            return left.count == right.count
                && left.allSatisfy { pair in
                    guard let other = right[pair.key] else {
                        return false
                    }
                    return repeats.contains(pair.key) || equivalent(pair.value, other, repeats: repeats)
                }
        default:
            guard let left = number(lhs), let right = number(rhs) else {
                return lhs == rhs
            }
            return abs(left - right) <= max(left.ulp, right.ulp) || (left.isNaN && right.isNaN)
        }
    }

    private static func number(_ value: LiquidValue) -> Double? {
        switch value {
        case .int(let integer): Double(integer)
        case .double(let double): double
        default: nil
        }
    }
}
