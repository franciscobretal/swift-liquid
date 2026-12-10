import Liquid
import LiquidTestSupport
import Testing

/// Every way a document can fail to read, with the kind of error and the byte offset it reports.
@Suite("JSON errors")
struct JSONErrorTests {
    private func expectError(
        _ json: String, _ kind: LiquidJSONError.Kind, at offset: Int, _ message: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let error = JSONHarness.error(json)
        #expect(error?.kind == kind, "\(json)", sourceLocation: sourceLocation)
        #expect(error?.offset == offset, "\(json)", sourceLocation: sourceLocation)
        #expect(error?.message == message, "\(json)", sourceLocation: sourceLocation)
    }

    @Test func emptyAndUnfinishedDocuments() {
        expectError("", .syntax, at: 0, "Expected a value, but the document ended")
        expectError("  \n", .syntax, at: 3, "Expected a value, but the document ended")
        expectError("[", .syntax, at: 1, "Expected a value, but the document ended")
        expectError("[1", .syntax, at: 2, "Expected ',' or ']', but the document ended")
        expectError(#"{"a":1"#, .syntax, at: 6, "Expected ',' or '}', but the document ended")
        expectError("{", .syntax, at: 1, "Expected a string key, but the document ended")
        expectError(#"{"a""#, .syntax, at: 4, "Expected ':' after an object key, but the document ended")
        expectError(#"{"a":"#, .syntax, at: 5, "Expected a value, but the document ended")
        expectError(#""abc"#, .syntax, at: 4, "Expected '\"' to close the string, but the document ended")
        expectError(#""a\"#, .syntax, at: 3, "Expected an escape after '\\', but the document ended")
        expectError("-", .syntax, at: 1, "Expected a digit, but the document ended")
    }

    @Test func trailingCommasAndMissingSeparators() {
        expectError("[1,]", .syntax, at: 3, "Expected a value, found ']'")
        expectError(#"{"a":1,}"#, .syntax, at: 7, "Expected a string key, found '}'")
        expectError("[,1]", .syntax, at: 1, "Expected a value, found ','")
        expectError("[1 2]", .syntax, at: 3, "Expected ',' or ']', found '2'")
        expectError(#"{"a":1 "b":2}"#, .syntax, at: 7, "Expected ',' or '}', found '\"'")
        expectError(#"{"a" 1}"#, .syntax, at: 5, "Expected ':' after an object key, found '1'")
        expectError("{1:2}", .syntax, at: 1, "Expected a string key, found '1'")
        expectError("{'a':1}", .syntax, at: 1, "Expected a string key, found '''")
        expectError("[1}", .syntax, at: 2, "Expected ',' or ']', found '}'")
    }

    @Test func commentsLiteralsAndTrailingContent() {
        expectError("// note\n1", .syntax, at: 0, "Expected a value, found '/'")
        expectError("[1 /* x */]", .syntax, at: 3, "Expected ',' or ']', found '/'")
        expectError("tru", .syntax, at: 3, "Expected 'true', but the document ended")
        expectError("nul1", .syntax, at: 3, "Expected 'null', found '1'")
        expectError("True", .syntax, at: 0, "Expected a value, found 'T'")
        expectError("NaN", .syntax, at: 0, "Expected a value, found 'N'")
        expectError("1 2", .syntax, at: 2, "Expected the end of the document after its value, found '2'")
        expectError("{} x", .syntax, at: 3, "Expected the end of the document after its value, found 'x'")
        expectError("truex", .syntax, at: 4, "Expected the end of the document after its value, found 'x'")
        expectError("\u{FEFF}1", .syntax, at: 0, "Expected a value, found byte 0xEF")
        expectError("\u{0}", .syntax, at: 0, "Expected a value, found byte 0x00")
        expectError("\u{0B}1", .syntax, at: 0, "Expected a value, found byte 0x0B")
    }

    @Test func malformedNumbers() {
        expectError("01", .syntax, at: 0, "Numbers cannot have leading zeros")
        expectError("-012", .syntax, at: 1, "Numbers cannot have leading zeros")
        expectError("+1", .syntax, at: 0, "Expected a value, found '+'")
        expectError("-a", .syntax, at: 1, "Expected a digit, found 'a'")
        expectError(".5", .syntax, at: 0, "Expected a value, found '.'")
        expectError("1.", .syntax, at: 2, "Expected a digit after '.', but the document ended")
        expectError("1.e5", .syntax, at: 2, "Expected a digit after '.', found 'e'")
        expectError("1e", .syntax, at: 2, "Expected a digit in the exponent, but the document ended")
        expectError("1e+", .syntax, at: 3, "Expected a digit in the exponent, but the document ended")
        expectError("[1E-x]", .syntax, at: 4, "Expected a digit in the exponent, found 'x'")
        expectError("0x10", .syntax, at: 1, "Expected the end of the document after its value, found 'x'")
        expectError("1.5.2", .syntax, at: 3, "Expected the end of the document after its value, found '.'")
    }

    @Test func numbersTooLargeForADouble() {
        expectError("1e400", .numberOutOfRange, at: 0, "Number is too large for a Double")
        expectError("[1, -1.8e308]", .numberOutOfRange, at: 4, "Number is too large for a Double")
        expectError(
            "1" + String(repeating: "0", count: 400), .numberOutOfRange, at: 0, "Number is too large for a Double")
    }

    @Test func invalidEscapes() {
        expectError(#""\x""#, .syntax, at: 1, "Invalid escape '\\x' in a string")
        expectError(#""\'""#, .syntax, at: 1, "Invalid escape '\\'' in a string")
        expectError("\"\\\u{1}\"", .syntax, at: 1, "Invalid escape '\\' followed by byte 0x01 in a string")
        expectError(#""\u12""#, .syntax, at: 5, "Expected four hexadecimal digits after '\\u', found '\"'")
        expectError(#""\u12G4""#, .syntax, at: 5, "Expected four hexadecimal digits after '\\u', found 'G'")
        expectError(#""\U0041""#, .syntax, at: 1, "Invalid escape '\\U' in a string")
    }

    @Test func loneSurrogates() {
        expectError(#""\ud800""#, .syntax, at: 1, "High surrogate \\uD800 is not followed by a low surrogate")
        expectError(#""\ud800x""#, .syntax, at: 1, "High surrogate \\uD800 is not followed by a low surrogate")
        expectError(#""\ud800\n""#, .syntax, at: 1, "High surrogate \\uD800 is not followed by a low surrogate")
        expectError(#""a\uDBFFA""#, .syntax, at: 2, "High surrogate \\uDBFF is not followed by a low surrogate")
        expectError(#""\ud800\ud800""#, .syntax, at: 1, "High surrogate \\uD800 is not followed by a low surrogate")
        expectError(#""\udc00""#, .syntax, at: 1, "Lone low surrogate \\uDC00 in a string")
        expectError(#""\uDFFF\uD800""#, .syntax, at: 1, "Lone low surrogate \\uDFFF in a string")
        expectError(#""\ud800\u12""#, .syntax, at: 11, "Expected four hexadecimal digits after '\\u', found '\"'")
    }

    @Test func controlCharactersMustBeEscaped() {
        expectError("\"a\nb\"", .syntax, at: 2, "Control character U+000A must be escaped in a string")
        expectError("\"\t\"", .syntax, at: 1, "Control character U+0009 must be escaped in a string")
        expectError("\"\u{1F}\"", .syntax, at: 1, "Control character U+001F must be escaped in a string")
        expectError("\"a\\n\u{0}\"", .syntax, at: 4, "Control character U+0000 must be escaped in a string")
    }

    @Test(
        arguments: [
            ([0x22, 0x80, 0x22], 1, "Invalid UTF-8 lead byte 0x80"),
            ([0x22, 0xC0, 0x80, 0x22], 1, "Invalid UTF-8 lead byte 0xC0"),
            ([0x22, 0xC1, 0xBF, 0x22], 1, "Invalid UTF-8 lead byte 0xC1"),
            ([0x22, 0xF5, 0x80, 0x80, 0x80, 0x22], 1, "Invalid UTF-8 lead byte 0xF5"),
            ([0x22, 0xFF, 0x22], 1, "Invalid UTF-8 lead byte 0xFF"),
            ([0x22, 0xC3, 0x22], 2, "Invalid UTF-8 sequence"),
            ([0x22, 0xE0, 0x80, 0x80, 0x22], 2, "Invalid UTF-8 sequence"),
            ([0x22, 0xED, 0xA0, 0x80, 0x22], 2, "Invalid UTF-8 sequence"),
            ([0x22, 0xF0, 0x80, 0x80, 0x80, 0x22], 2, "Invalid UTF-8 sequence"),
            ([0x22, 0xF4, 0x90, 0x80, 0x80, 0x22], 2, "Invalid UTF-8 sequence"),
            ([0x22, 0xE2, 0x82, 0x22], 3, "Invalid UTF-8 sequence"),
            ([0x22, 0x5C, 0x6E, 0xE2, 0x82], 5, "Invalid UTF-8 sequence"),
            ([0x22, 0xF0, 0x9F, 0x98], 4, "Invalid UTF-8 sequence"),
        ] as [([UInt8], Int, String)])
    func invalidUTF8InStrings(bytes: [UInt8], offset: Int, message: String) {
        let error = JSONHarness.error(bytes)
        #expect(error?.kind == .invalidUTF8)
        #expect(error?.offset == offset)
        #expect(error?.message == message)
    }

    @Test func invalidUTF8OutsideStrings() {
        let error = JSONHarness.error([0x5B, 0xC3, 0xA9, 0x5D])
        #expect(error?.kind == .syntax)
        #expect(error?.message == "Expected a value, found byte 0xC3")
    }

    @Test func linesAndColumnsCountScalars() throws {
        let error = try #require(JSONHarness.error("{\n  \"é\": [1,\n  2,]}"))
        #expect(error.offset == 18)
        #expect(error.line == 3)
        #expect(error.column == 5)
        #expect(error.description == "JSON syntax error at line 3, column 5 (byte 18): Expected a value, found ']'")
    }

    @Test func linesAndColumnsFarIntoALargeDocument() throws {
        let lines = String(repeating: "[1,\n", count: 100) + "  é,]" + String(repeating: "]", count: 100)
        let error = try #require(JSONHarness.error(lines))
        #expect(error.line == 101)
        #expect(error.column == 3)
        #expect(error.offset == 402)
        #expect(error.message == "Expected a value, found byte 0xC3")
    }

    @Test func kindsDescribeThemselves() {
        let kinds: [LiquidJSONError.Kind] = [.syntax, .invalidUTF8, .numberOutOfRange, .depthExceeded]
        #expect(kinds.map(\.description) == ["syntax", "UTF-8", "number", "depth"])
        let error = JSONHarness.error("\n [[[1]]]", maxDepth: 2)
        let expected =
            "JSON depth error at line 2, column 4 (byte 4): "
            + "Arrays and objects are nested deeper than the limit of 2 levels"
        #expect(error?.description == expected)
    }
}
