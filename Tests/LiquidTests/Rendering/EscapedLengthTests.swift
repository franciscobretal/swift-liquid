import Liquid
import LiquidTestSupport
import Testing

/// Escaping reads a short piece from the string and a longer one from a copy of its bytes, and so do the `escape`
/// and `url_encode` filters. Either way the text is that of escaping each byte on its own, and the
/// escaped length is what counts against the limits.
@Suite("Escaped text of every length")
struct EscapedLengthTests {
    private let html = Rendering.environment(escaping: .html)

    /// Escaping one scalar at a time, the plain way.
    private static func reference(_ text: String) -> String {
        var escaped = ""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "&": escaped += "&amp;"
            case "<": escaped += "&lt;"
            case ">": escaped += "&gt;"
            case "\"": escaped += "&quot;"
            case "'": escaped += "&#39;"
            default: escaped.unicodeScalars.append(scalar)
            }
        }
        return escaped
    }

    /// Text of each length around the one where the way of reading changes, with markup, multibyte text and both.
    private static let samples: [String] = (0...40).flatMap { length -> [String] in
        let plain = String(repeating: "a", count: length)
        let marked = String(String(repeating: "<&>\"'x", count: length).prefix(length))
        let wide = String(String(repeating: "é€😀<", count: length).prefix(length))
        return [plain, marked, wide, plain + "&", "<" + plain, plain + "é", wide + "'" + plain]
    }

    @Test func outputIsEscapedByteForByteAtEveryLength() throws {
        for text in Self.samples {
            #expect(try Rendering.render("{{ v }}", ["v": .string(text)], in: html) == Self.reference(text))
        }
    }

    @Test func theEscapeFilterEscapesByteForByteAtEveryLength() throws {
        for text in Self.samples {
            #expect(try Rendering.render("{{ v | escape }}", ["v": .string(text)]) == Self.reference(text))
        }
    }

    /// Text of each length around the one from which a filter reads a copy of the bytes.
    private static let filterSamples: [String] = (56...72).flatMap { length -> [String] in
        let plain = String(repeating: "a", count: length)
        let marked = String(String(repeating: "<&>\"' x~é", count: length).prefix(length))
        return [plain, marked, plain + " ", "é" + plain, plain + "&"]
    }

    @Test func theEscapeFilterEscapesByteForByteAroundTheLengthItCopiesFrom() throws {
        for text in Self.filterSamples + [String(repeating: "plain text with nothing to escape, ", count: 40)] {
            #expect(try Rendering.render("{{ v | escape }}", ["v": .string(text)]) == Self.reference(text))
        }
    }

    /// `CGI.escape`, the plain way.
    private static func encodedReference(_ text: String) -> String {
        text.utf8.map { byte -> String in
            switch byte {
            case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
                UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "_"), UInt8(ascii: "."), UInt8(ascii: "-"),
                UInt8(ascii: "~"):
                String(decoding: [byte], as: UTF8.self)
            case UInt8(ascii: " "): "+"
            default: "%" + (byte < 16 ? "0" : "") + String(byte, radix: 16, uppercase: true)
            }
        }.joined()
    }

    @Test func urlEncodeEncodesByteForByteAtEveryLength() throws {
        for text in Self.samples + Self.filterSamples {
            #expect(
                try Rendering.render("{{ v | url_encode }}", ["v": .string(text)]) == Self.encodedReference(text))
        }
    }

    /// Escaped or encoded text is never shorter than the text, so text over the limit as it is fails whatever it
    /// holds, short or long, before a filter copies its bytes to read them.
    @Test(arguments: ["escape", "url_encode"], [8, 64, 65, 100_000])
    func textOverTheLimitAsItIsFailsWhateverItHolds(filter: String, length: Int) {
        let limits = LiquidLimits(maxAssignBytes: length - 1, maxRenderDuration: nil)
        let breached = Rendering.environment(limits: limits)
        for text in [String(repeating: "a", count: length), String(repeating: "&", count: length)] {
            let error = Rendering.error("{{ v | \(filter) }}", ["v": .string(text)], in: breached)
            #expect(error?.kind == .limitExceeded(.assignBytes))
        }
        let fits = Rendering.environment(limits: LiquidLimits(maxAssignBytes: length, maxRenderDuration: nil))
        let plain = String(repeating: "a", count: length)
        #expect(throws: Never.self) { try Rendering.render("{{ v | \(filter) }}", ["v": .string(plain)], in: fits) }
    }

    @Test func aLongPieceAfterAShortOneAndBack() throws {
        let long = String(repeating: "<long & wide é>", count: 2_000)
        let globals: [String: LiquidValue] = ["s": "<a>", "l": .string(long)]
        let expected = "&lt;a&gt;" + Self.reference(long) + "&lt;a&gt;" + Self.reference(long)
        #expect(try Rendering.render("{{ s }}{{ l }}{{ s }}{{ l }}", globals, in: html) == expected)
    }

    @Test(arguments: [3, 15, 16, 17, 64])
    func theEscapedLengthIsWhatTheOutputLimitCounts(length: Int) {
        let text = String(repeating: "&", count: length)
        let fits = Rendering.environment(
            escaping: .html, limits: LiquidLimits(maxOutputBytes: length * 5, maxRenderDuration: nil))
        #expect(throws: Never.self) { try Rendering.render("{{ v }}", ["v": .string(text)], in: fits) }
        let breached = Rendering.environment(
            escaping: .html, limits: LiquidLimits(maxOutputBytes: length * 5 - 1, maxRenderDuration: nil))
        let error = Rendering.error("{{ v }}", ["v": .string(text)], in: breached)
        #expect(error?.kind == .limitExceeded(.outputBytes))
    }

    @Test(arguments: [3, 15, 16, 17, 64])
    func aBreachWritesNothingOfThePiece(length: Int) throws {
        let environment = Rendering.environment(
            escaping: .html, limits: LiquidLimits(maxOutputBytes: length * 5, maxRenderDuration: nil))
        var buffer = OutputBuffer()
        let template = try environment.parse("ok{{ v }}")
        let text = String(repeating: "&", count: length)
        #expect(throws: LiquidError.self) { try template.render(["v": .string(text)], into: &buffer) }
        #expect(buffer.text == "ok")
        #expect(buffer.byteCount == 2)
    }

    @Test(arguments: [3, 15, 16, 17, 64])
    func theEscapedLengthIsWhatTheCaptureLimitCounts(length: Int) {
        let text = String(repeating: "<", count: length)
        let source = "{% capture c %}{{ v }}{% endcapture %}"
        let fits = Rendering.environment(
            escaping: .html, limits: LiquidLimits(maxAssignBytes: length * 4, maxRenderDuration: nil))
        #expect(throws: Never.self) { try Rendering.render(source, ["v": .string(text)], in: fits) }
        let breached = Rendering.environment(
            escaping: .html, limits: LiquidLimits(maxAssignBytes: length * 4 - 1, maxRenderDuration: nil))
        #expect(Rendering.error(source, ["v": .string(text)], in: breached)?.kind == .limitExceeded(.assignBytes))
    }

    @Test func theEscapeFilterChecksTheEscapedLength() {
        let text = String(repeating: "\"", count: 100)
        let fits = Rendering.environment(limits: LiquidLimits(maxAssignBytes: 600, maxRenderDuration: nil))
        #expect(throws: Never.self) { try Rendering.render("{{ v | escape }}", ["v": .string(text)], in: fits) }
        let breached = Rendering.environment(limits: LiquidLimits(maxAssignBytes: 599, maxRenderDuration: nil))
        let error = Rendering.error("{{ v | escape }}", ["v": .string(text)], in: breached)
        #expect(error?.kind == .limitExceeded(.assignBytes))
    }

    @Test func urlEncodeChecksTheEncodedLength() throws {
        let text = String(repeating: "é ", count: 50)
        let encoded = String(repeating: "%C3%A9+", count: 50)
        let fits = Rendering.environment(limits: LiquidLimits(maxAssignBytes: 350, maxRenderDuration: nil))
        #expect(try Rendering.render("{{ v | url_encode }}", ["v": .string(text)], in: fits) == encoded)
        let breached = Rendering.environment(limits: LiquidLimits(maxAssignBytes: 349, maxRenderDuration: nil))
        let error = Rendering.error("{{ v | url_encode }}", ["v": .string(text)], in: breached)
        #expect(error?.kind == .limitExceeded(.assignBytes))
        #expect(try Rendering.render("{{ 'a-b_c.d~e' | url_encode }}|{{ 'a b' | url_encode }}") == "a-b_c.d~e|a+b")
    }

    @Test func sizeCountsScalarsInASCIIAndInOtherText() throws {
        let globals: [String: LiquidValue] = ["a": "plain", "w": "héllo €😀", "e": ""]
        #expect(try Rendering.render("{{ a.size }} {{ w.size }} {{ e.size }}", globals) == "5 8 0")
        #expect(try Rendering.render("{{ a | size }} {{ w | size }} {{ w | truncate: 6 }}", globals) == "5 8 hél...")
    }

    @Test func changingCaseKeepsOnlyASCIISafeTextSafe() throws {
        let globals: [String: LiquidValue] = ["s": .safe("<b>Ok</b>"), "w": .safe("<b>é</b>"), "p": "<b>"]
        #expect(try Rendering.render("{{ s | upcase }}", globals, in: html) == "<B>OK</B>")
        #expect(try Rendering.render("{{ w | upcase }}", globals, in: html) == "&lt;B&gt;É&lt;/B&gt;")
        #expect(try Rendering.render("{{ p | downcase }}", globals, in: html) == "&lt;b&gt;")
    }
}
