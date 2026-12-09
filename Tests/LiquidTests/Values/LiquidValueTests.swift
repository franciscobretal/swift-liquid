import Foundation
import Liquid
import Testing

@Suite("LiquidValue")
struct LiquidValueTests {
    @Test func onlyNilAndFalseAreFalsy() {
        #expect(!LiquidValue.null.isTruthy)
        #expect(!LiquidValue.bool(false).isTruthy)
        let truthy: [LiquidValue] = [true, 0, 0.0, "", [], [:], .safe(""), .range(LiquidRange(1, 0))]
        #expect(truthy.allSatisfy { $0.isTruthy })
    }

    @Test func literalsBuildTheMatchingCases() {
        let string: LiquidValue = "a"
        let int: LiquidValue = 1
        let double: LiquidValue = 1.5
        let bool: LiquidValue = true
        let array: LiquidValue = [1, "b"]
        let object: LiquidValue = ["k": 1]
        #expect(string == .string("a"))
        #expect(int == .int(1))
        #expect(double == .double(1.5))
        #expect(bool == .bool(true))
        #expect(array == .array([.int(1), .string("b")]))
        #expect(object == .object(LiquidObject([("k", .int(1))])))
    }

    @Test func structuralEqualityDistinguishesCases() {
        #expect(LiquidValue.int(1) != .double(1))
        #expect(LiquidValue.string("a") != .safe("a"))
        #expect(Set<LiquidValue>([1, 1, "1"]).count == 2)
    }

    @Test func decodesJSON() throws {
        let json =
            #"{"title": "Hello", "count": 3, "ratio": 0.5, "big": 1e30, "on": true, "none": null, "tags": ["a", 1]}"#
        let value = try JSONDecoder().decode(LiquidValue.self, from: Data(json.utf8))
        guard case .object(let object) = value else {
            Issue.record("expected an object")
            return
        }
        #expect(object["title"] == "Hello")
        #expect(object["count"] == .int(3))
        #expect(object["ratio"] == .double(0.5))
        #expect(object["big"] == .double(1e30))
        #expect(object["on"] == .bool(true))
        #expect(object["none"] == .null)
        #expect(object["tags"] == ["a", 1])
    }

    @Test func decodesScalarsAndArrays() throws {
        let decoder = JSONDecoder()
        #expect(try decoder.decode(LiquidValue.self, from: Data("[]".utf8)) == .array([]))
        #expect(try decoder.decode(LiquidValue.self, from: Data(#""x""#.utf8)) == "x")
        #expect(try decoder.decode(LiquidValue.self, from: Data("-7".utf8)) == .int(-7))
        #expect(try decoder.decode([LiquidValue].self, from: Data("[null, false]".utf8)) == [.null, false])
    }

    @Test func codingKeyAcceptsIntegers() {
        let key = LiquidValueCodingKeyProbe.key(intValue: 4)
        #expect(key == "4")
    }
}

/// Exercises the integer path of the decoder's coding key through a decoder that asks for it.
enum LiquidValueCodingKeyProbe {
    static func key(intValue: Int) -> String? {
        let decoder = JSONDecoder()
        let data = Data(#"{"\#(intValue)": 1}"#.utf8)
        guard case .object(let object)? = try? decoder.decode(LiquidValue.self, from: data) else {
            return nil
        }
        return object.keys.first
    }
}
