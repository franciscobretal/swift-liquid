import Liquid
import LiquidTestSupport
import Testing

@Suite("URL and Base64 filters")
struct URLFilterTests {
    @Test func urlEncode() throws {
        #expect(
            try apply("url_encode", "email address is bob@example.com!", []) == "email+address+is+bob%40example.com%21")
        #expect(try apply("url_encode", "a-b_c.d~e*f/g", []) == "a-b_c.d~e%2Af%2Fg")
        #expect(try apply("url_encode", "é", []) == "%C3%A9")
        #expect(try apply("url_encode", 5, []) == "5")
        #expect(try apply("url_encode", .null, []) == .null)
    }

    @Test func urlDecode() throws {
        #expect(
            try apply("url_decode", "email+address+is+bob%40example.com%21", []) == "email address is bob@example.com!")
        #expect(try apply("url_decode", "%C3%a9", []) == "é")
        #expect(try apply("url_decode", "100%", []) == "100%")
        #expect(try apply("url_decode", "%zz%4", []) == "%zz%4")
        #expect(try apply("url_decode", .null, []) == .null)
        #expect(failure("url_decode", "%FF", [])?.message == "invalid byte sequence in UTF-8")
    }

    @Test func urlEncodingIsBoundedByTheLimit() {
        let context = FilterHarness.limited(8)
        #expect(failure("url_encode", "éé", [], context: context)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("url_encode", "é", [], context: context) == nil)
    }

    @Test func base64() throws {
        #expect(try apply("base64_encode", "_#/.", []) == "XyMvLg==")
        #expect(try apply("base64_encode", "ab", []) == "YWI=")
        #expect(try apply("base64_encode", "", []) == "")
        #expect(try apply("base64_encode", 5, []) == "NQ==")
        #expect(try apply("base64_decode", "XyMvLg==", []) == "_#/.")
        #expect(try apply("base64_decode", "YWI=", []) == "ab")
        #expect(try apply("base64_decode", .null, []) == "")
        #expect(try apply("base64_encode", "?>?", []) == "Pz4/")
        #expect(try apply("base64_url_safe_encode", "?>?", []) == "Pz4_")
        #expect(try apply("base64_url_safe_decode", "Pz4_", []) == "?>?")
        #expect(try apply("base64_url_safe_decode", "Pz4/", []) == "?>?")
        #expect(try apply("base64_url_safe_decode", "YWI", []) == "ab")
        #expect(try apply("base64_decode", "/w==", []) == "\u{FFFD}")
    }

    @Test func base64RejectsInvalidInput() {
        for invalid: LiquidValue in ["5", "YWI", "Y===", "YW=I", "YW!=", "Pz4_"] {
            #expect(failure("base64_decode", invalid, [])?.message == "invalid base64 provided to base64_decode")
        }
        #expect(
            failure("base64_url_safe_decode", "5", [])?.message
                == "invalid base64 provided to base64_url_safe_decode")
        #expect(failure("base64_url_safe_decode", "Pz4+=", [])?.kind == .argument)
        #expect(failure("base64_encode", "a", [1])?.kind == .argument)
    }

    @Test func base64IsBoundedByTheLimit() {
        let context = FilterHarness.limited(8)
        #expect(failure("base64_encode", "abcdefg", [], context: context)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("base64_encode", "abcdef", [], context: context) == nil)
        #expect(failure("base64_decode", "//////8=", [], context: context)?.kind == .limitExceeded(.assignBytes))
    }
}
