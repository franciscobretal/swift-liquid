import Foundation
import Liquid
import LiquidTestSupport
import Testing

/// Reading JSON into values: every grammar rule, the mapping of numbers, and the order of object keys.
@Suite("JSON reader")
struct JSONReaderTests {
    @Test(arguments: [
        ("null", LiquidValue.null), ("true", .bool(true)), ("false", .bool(false)), ("0", .int(0)),
        ("\"\"", .string("")), ("\"text\"", .string("text")), ("[]", .array([])), ("{}", .object([:])),
        (" \t\r\n 7 \t\r\n ", .int(7)), ("[ ]", .array([])), ("{ \n }", .object([:])),
    ])
    func scalarsAndEmptyContainersAtTheTopLevel(json: String, expected: LiquidValue) throws {
        #expect(try LiquidValue(json: json) == expected)
    }

    @Test func nestedContainers() throws {
        let value = try LiquidValue(json: #" { "a" : [ 1 , { "b" : null } , [ ] ] , "c" : { } } "#)
        #expect(value == ["a": [1, ["b": .null], []], "c": .object([:])])
    }

    @Test func objectsKeepTheDocumentOrder() throws {
        let value = try LiquidValue(json: #"{"z": 1, "a": 2, "m": {"y": 3, "b": 4}, "0": 5}"#)
        guard case .object(let object) = value, case .object(let inner)? = object["m"] else {
            Issue.record("expected nested objects")
            return
        }
        #expect(object.keys == ["z", "a", "m", "0"])
        #expect(inner.keys == ["y", "b"])
    }

    @Test func largeObjectsKeepTheDocumentOrder() throws {
        let keys = (0..<500).map { "k\(($0 * 7919) % 500)" }
        let json = "{" + keys.map { "\"\($0)\": 1" }.joined(separator: ",") + "}"
        guard case .object(let object) = try LiquidValue(json: json) else {
            Issue.record("expected an object")
            return
        }
        #expect(object.keys == keys)
    }

    @Test func aRepeatedKeyKeepsItsFirstPositionAndItsLastValue() throws {
        let value = try LiquidValue(json: #"{"a": 1, "b": 2, "a": 3, "c": 4, "b": 5}"#)
        guard case .object(let object) = value else {
            Issue.record("expected an object")
            return
        }
        #expect(object.keys == ["a", "b", "c"])
        #expect(object.values == [3, 5, 4])
    }

    @Test(arguments: [
        (#""\"\\\/\b\f\n\r\t""#, "\"\\/\u{08}\u{0C}\n\r\t"),
        (#""Aé日\u0000""#, "Aé日\u{0}"),
        (#""😀""#, "😀"), (#""𝄞 x""#, "𝄞 x"), (#""a b""#, "a b"),
        (#""é日😀 plain""#, "é日😀 plain"), (#""\n""#, "\n"), (#""x\\""#, "x\\"),
        (#""\u007f\u0080߿ࠀ￿""#, "\u{7F}\u{80}\u{7FF}\u{800}\u{FFFF}"),
    ])
    func stringsAndEscapes(json: String, expected: String) throws {
        #expect(try LiquidValue(json: json) == .string(expected))
    }

    @Test func everyValidUTF8LengthIsKept() throws {
        let text = "\u{7F}\u{80}\u{7FF}\u{800}\u{D7FF}\u{E000}\u{FFFF}\u{10000}\u{40000}\u{10FFFF}"
        #expect(try LiquidValue(json: "\"\(text)\"") == .string(text))
    }

    @Test(arguments: [
        ("0", LiquidValue.int(0)), ("-0", .int(0)), ("42", .int(42)), ("-42", .int(-42)),
        ("9223372036854775807", .int(Int.max)), ("-9223372036854775808", .int(Int.min)),
        ("9223372036854775808", .double(9_223_372_036_854_775_808)),
        ("-9223372036854775809", .double(-9.223372036854775808e18)),
        ("100000000000000000000", .double(1e20)), ("1.0", .double(1)), ("1e2", .double(100)), ("1E2", .double(100)),
        ("1e+2", .double(100)), ("1e-2", .double(0.01)), ("-1.5", .double(-1.5)), ("0.1", .double(0.1)),
        ("123.456e-7", .double(123.456e-7)), ("1e308", .double(1e308)), ("1e-400", .double(0)),
        ("4.9406564584124654e-324", .double(.leastNonzeroMagnitude)),
        ("1.7976931348623157e308", .double(.greatestFiniteMagnitude)),
        ("0.30000000000000004", .double(0.30000000000000004)), ("9007199254740993.0", .double(9_007_199_254_740_992)),
        ("1e0000000000000000000000000001", .double(10)), ("0e99999", .double(0)), ("1e-0", .double(1)),
        ("0.000000000000000000000000000001", .double(1e-30)),
        ("12345678901234567890.5", .double(12345678901234567890.5)),
    ])
    func numbers(json: String, expected: LiquidValue) throws {
        #expect(try LiquidValue(json: json) == expected)
    }

    /// Numbers longer than some toolchains' `Double(_:)` accepts (16 KiB) read the same on every toolchain.
    @Test func longNumbersReadToTheNearestDouble() throws {
        let ones = String(repeating: "1", count: 20_000)
        let zeros = String(repeating: "0", count: 17_000)
        #expect(try LiquidValue(json: "0." + ones) == .double(0.1111111111111111))
        #expect(try LiquidValue(json: "-0." + zeros + "1") == .double(-0.0))
        #expect(try LiquidValue(json: "0." + String(repeating: "0", count: 300) + "1" + zeros) == .double(1e-301))
        #expect(try LiquidValue(json: "1" + zeros + "e-17000") == .double(1))
        #expect(try LiquidValue(json: "1" + zeros + ".5e-17000") == .double(1))
        #expect(try LiquidValue(json: "0." + zeros + "1e17001") == .double(1))
        #expect(try LiquidValue(json: "1e-" + ones) == .double(0))
        #expect(try LiquidValue(json: "-1e-" + ones) == .double(-0.0))
        #expect(try LiquidValue(json: "0e" + ones) == .double(0))
        #expect(JSONHarness.error("1e" + ones)?.kind == .numberOutOfRange)
        #expect(JSONHarness.error("-1e+" + ones)?.kind == .numberOutOfRange)
        #expect(JSONHarness.error("1" + zeros)?.kind == .numberOutOfRange)
    }

    /// The standard library's parser traps on these numbers; the reader reads them without it.
    @Test func numbersThatTrapTheStandardLibraryAreRead() throws {
        #expect(try LiquidValue(json: TrappingDecimals.long) == .double(TrappingDecimals.longValue))
        #expect(try LiquidValue(json: "[-" + TrappingDecimals.long + "]") == [.double(-TrappingDecimals.longValue)])
        #expect(try LiquidValue(json: TrappingDecimals.short) == .double(TrappingDecimals.shortValue))
        let digits = TrappingDecimals.long.filter { $0 != "." }
        #expect(try LiquidValue(json: "0.\(digits.prefix(163))1e150") == .double(TrappingDecimals.longValue))
        #expect(try LiquidValue(json: "\(digits)e-314") == .double(9.223388888888889e-151))
        #expect(try LiquidValue(json: "\(digits)E+100") == .double(9.223388888888889e263))
        #expect(JSONHarness.error("\(digits)e200")?.kind == .numberOutOfRange)
    }

    /// Bits computed apart, for the numbers that decide how many digits the reader must keep.
    @Test func numbersReadToTheBitsExactArithmeticGives() throws {
        for (digits, exponent, bits) in ExactDecimals.cases {
            let expected = Double(bitPattern: bits)
            #expect(try LiquidValue(json: "\(digits)e\(exponent)") == .double(expected), "\(digits)e\(exponent)")
            #expect(try LiquidValue(json: "-0.\(digits)E\(exponent + digits.count)") == .double(-expected))
        }
    }

    /// An exponent that cancels the shift of more than a million digits still lands on the value written.
    @Test func exponentsCancelVeryLongRunsOfDigits() throws {
        let zeros = String(repeating: "0", count: 1_100_000)
        #expect(try LiquidValue(json: "0." + zeros + "1e1100001") == .double(1))
        #expect(try LiquidValue(json: "1" + zeros + "e-1100000") == .double(1))
    }

    /// Digits dropped past the 768 kept still decide a tie: any nonzero one rounds up, and zeros leave it a tie.
    @Test func droppedDigitsBreakTies() throws {
        let padding = String(repeating: "0", count: 900)
        #expect(try LiquidValue(json: "9007199254740993." + padding) == .double(9_007_199_254_740_992))
        #expect(try LiquidValue(json: "9007199254740993." + padding + "1") == .double(9_007_199_254_740_994))
        #expect(try LiquidValue(json: "9007199254740995." + padding) == .double(9_007_199_254_740_996))
        let below = "9007199254740992." + String(repeating: "9", count: 900)
        #expect(try LiquidValue(json: below) == .double(9_007_199_254_740_992))
        #expect(try LiquidValue(json: "1.7976931348623158e308") == .double(.greatestFiniteMagnitude))
        #expect(JSONHarness.error("1.7976931348623159e308")?.kind == .numberOutOfRange)
        #expect(try LiquidValue(json: "2.4703282292062328e-324") == .double(.leastNonzeroMagnitude))
        #expect(try LiquidValue(json: "2.4703282292062327e-324") == .double(0))
    }

    @Test func negativeZeroKeepsItsSignOnlyAsADouble() throws {
        guard case .double(let value) = try LiquidValue(json: "-0.0") else {
            Issue.record("expected a double")
            return
        }
        #expect(value == 0 && value.sign == .minus)
        guard case .double(let exponent) = try LiquidValue(json: "-0e5") else {
            Issue.record("expected a double")
            return
        }
        #expect(exponent.sign == .minus)
    }

    /// Doubles written with up to 17 significant digits round-trip through the shortest description Swift prints.
    @Test func doublesRoundTripTheirDescription() throws {
        var state: UInt64 = 0x5EED
        for _ in 0..<2_000 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let value = Double(bitPattern: state & 0x7FEF_FFFF_FFFF_FFFF)
            let text = "\(value)".contains(".") || "\(value)".contains("e") ? "\(value)" : "\(value).0"
            #expect(try LiquidValue(json: text) == .double(value), "\(text)")
        }
    }

    @Test func numbersInsideContainersEndAtTheirDelimiter() throws {
        #expect(try LiquidValue(json: "[1,-2,3.5,4e1]") == [1, -2, 3.5, 40.0])
        #expect(try LiquidValue(json: #"{"a":0}"#) == ["a": 0])
    }

    @Test func bytesAndDataReadLikeStrings() throws {
        let text = #"{"title": "Shirt", "price": 1999}"#
        let expected = try LiquidValue(json: text)
        #expect(try LiquidValue(json: Array(text.utf8)) == expected)
        #expect(try LiquidValue(json: Data(text.utf8)) == expected)
        #expect(try LiquidValue(json: Array(("  " + text).utf8)[2...]) == expected)
    }

    @Test func agreesWithJSONDecoderOnARealisticDocument() throws {
        let json = #"""
            {"product": {"title": "Shirt", "tags": ["cotton", "blue"], "price": 19.99, "stock": 3,
             "variants": [{"sku": "S-1", "available": true}, {"sku": "S-2", "available": false, "note": null}]}}
            """#
        let decoded = try JSONDecoder().decode(LiquidValue.self, from: Data(json.utf8))
        #expect(try LiquidValue(json: json) == decoded)
    }
}
