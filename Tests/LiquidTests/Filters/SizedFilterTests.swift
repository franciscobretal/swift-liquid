import Liquid
import LiquidTestSupport
import Testing

/// `escape`, `url_encode` and the case filters count their result's length first, check it once and build it in one
/// allocation, returning text that needs no change as it is.
@Suite("Filters that size their result first")
struct SizedFilterTests {
    @Test func escapeChecksTheEscapedLengthExactly() throws {
        let text = String(repeating: "<'", count: 5)
        #expect(
            try apply("escape", .string(text), [], context: FilterHarness.limited(45))
                == .safe(
                    String(repeating: "&lt;&#39;", count: 5)))
        #expect(
            failure("escape", .string(text), [], context: FilterHarness.limited(44))?.kind
                == .limitExceeded(.assignBytes))
        #expect(try apply("escape", "plain é", []) == .safe("plain é"))
        #expect(failure("escape", "plain", [], context: FilterHarness.limited(4))?.kind == .limitExceeded(.assignBytes))
    }

    @Test func urlEncodeChecksTheEncodedLengthExactly() throws {
        let all = String(decoding: Array(0x20..<0x7F) as [UInt8], as: UTF8.self) + "é"
        let expected =
            "+%21%22%23%24%25%26%27%28%29%2A%2B%2C-.%2F0123456789%3A%3B%3C%3D%3E%3F%40ABCDEFGHIJKLMNOPQRSTUVWXYZ%5B%5C%5D%5E_%60"
            + "abcdefghijklmnopqrstuvwxyz%7B%7C%7D~%C3%A9"
        #expect(try apply("url_encode", .string(all), []) == .string(expected))
        #expect(try apply("url_encode", "a b", [], context: FilterHarness.limited(3)) == "a+b")
        #expect(failure("url_encode", "é", [], context: FilterHarness.limited(5))?.kind == .limitExceeded(.assignBytes))
        #expect(try apply("url_encode", "é", [], context: FilterHarness.limited(6)) == "%C3%A9")
    }

    @Test func asciiCaseMappingChecksOnce() throws {
        #expect(try apply("upcase", "abc-XYZ", [], context: FilterHarness.limited(7)) == "ABC-XYZ")
        #expect(
            failure("downcase", "ABCDEFGH", [], context: FilterHarness.limited(7))?.kind
                == .limitExceeded(.assignBytes))
        #expect(try apply("upcase", "straße", []) == "STRASSE")
        #expect(try apply("capitalize", "hELLO", []) == "Hello")
    }

    @Test func isoWeekIsReadOnlyByItsDirectives() throws {
        #expect(try apply("date", "2021-01-03", ["%G-W%V %g"]) == "2020-W53 20")
        #expect(try apply("date", "2021-01-03", ["%Y %U %W"]) == "2021 01 00")
    }
}
