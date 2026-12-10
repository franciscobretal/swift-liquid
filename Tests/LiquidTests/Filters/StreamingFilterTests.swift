import Liquid
import LiquidTestSupport
import Testing

/// Filters over large input build their result as they scan, charging each piece, rather than collecting matches,
/// words or decoded values first.
@Suite("Filters on large input")
struct StreamingFilterTests {
    private let large = 8 << 20

    @Test func splitDropsTrailingEmptyPiecesWithoutCollectingThem() throws {
        #expect(try apply("split", .string(String(repeating: ",", count: large)), [","]) == [])
        #expect(try apply("split", ",,a,,b,,", [","]) == ["", "", "a", "", "b"])
        #expect(try apply("split", "  a  b  ", [" "]) == ["a", "b"])
        let many = String(repeating: ",", count: large) + "x"
        #expect(failure("split", .string(many), [","])?.kind == .limitExceeded(.assignBytes))
        let words = String(repeating: "a ", count: 1 << 20)
        #expect(failure("split", .string(words), [" "])?.kind == .limitExceeded(.assignBytes))
    }

    @Test func truncatewordsCountsNoFurtherThanItNeeds() throws {
        let words = String(repeating: "word ", count: 1 << 20)
        #expect(try apply("truncatewords", .string(words), [.int(Int.max)]) == .string(words))
        #expect(try apply("truncatewords", .string(words), [3]) == "word word word...")
        #expect(try apply("truncatewords", "  one   two ", [2]) == "  one   two ")
        #expect(try apply("truncatewords", "one two three", [2, ""]) == "one two")
    }

    @Test func sliceWalksTheText() throws {
        let text = String(repeating: "é", count: 1 << 20)
        #expect(try apply("slice", .string(text), [-2, 5]) == "éé")
        #expect(try apply("slice", .string(text), [.int(1 << 20)]) == "")
        #expect(try apply("slice", "héllo", [1, 3]) == "éll")
        #expect(try apply("slice", "héllo", [-9]) == "")
        #expect(
            failure("slice", .string(text), [0, LiquidValue.int(Int.max)], context: FilterHarness.limited(100))?.kind
                == .limitExceeded(.assignBytes))
    }

    @Test func replaceAndRemoveStreamTheirMatches() throws {
        let text = String(repeating: "ab", count: 1 << 20)
        #expect(try apply("remove", .string(text), ["b"]) == .string(String(repeating: "a", count: 1 << 20)))
        #expect(
            failure("replace", .string(text), ["b", "xyz"], context: FilterHarness.limited(1 << 21))?.kind
                == .limitExceeded(.assignBytes))
        #expect(try apply("replace", "aaaa", ["aa", "b"]) == "bb")
    }

    @Test func longTextIsNotADate() throws {
        let padded = "2016-03-14" + String(repeating: " ", count: 119)
        #expect(try apply("date", .string(padded), ["%Y"]) == .string(padded))
        let fits = "2016-03-14" + String(repeating: " ", count: 118)
        #expect(try apply("date", .string(fits), ["%Y"]) == "2016")
        let huge = String(repeating: "March ", count: 1 << 20)
        #expect(try apply("date", .string(huge), ["%Y"]) == .string(huge))
    }

    @Test func base64DecodingIsStrictAndBounded() throws {
        #expect(try apply("base64_decode", "QQ==", []) == "A")
        #expect(try apply("base64_decode", "QUI=", []) == "AB")
        #expect(failure("base64_decode", "QR==", [])?.message == "invalid base64 provided to base64_decode")
        #expect(failure("base64_decode", "QUJ=", [])?.kind == .argument)
        #expect(failure("base64_decode", "Q===", [])?.kind == .argument)
        #expect(failure("base64_decode", "QQ==QQ==", [])?.kind == .argument)
        #expect(failure("base64_url_safe_decode", "QR", [])?.kind == .argument)
        #expect(
            try apply("base64_url_safe_decode", "-_8", []) == .string(String(decoding: [0xFB, 0xFF], as: UTF8.self)))
        #expect(
            try apply("base64_url_safe_decode", "+/8=", []) == .string(String(decoding: [0xFB, 0xFF], as: UTF8.self)))
        let long = String(repeating: "QUJD", count: 1 << 20)
        #expect(
            failure("base64_decode", .string(long), [], context: FilterHarness.limited(1 << 20))?.kind
                == .limitExceeded(.assignBytes))
        #expect(try apply("base64_decode", .string(long), []) == .string(String(repeating: "ABC", count: 1 << 20)))
    }
}
