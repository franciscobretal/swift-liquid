import LiquidTestSupport
import Testing

@testable import Liquid

/// The output buffer escapes a piece from a copy of its bytes, in scratch storage the renderer lends it. The copy
/// is made only once the piece is known to fit unescaped, the scratch comes back empty, and the text is that of
/// escaping each scalar on its own, whatever the lengths of the runs between the escapes.
@Suite("Output buffer escaping")
struct OutputBufferEscapingTests {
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

    /// The seed of the random pieces, fixed so that a failure is the same on every run.
    private static let seed: UInt64 = 0xE5CA_9E

    /// Run lengths either side of each length the escaping treats differently: what a string holds inline, a run
    /// long enough to be appended from the piece, and what is gathered before it is appended.
    private static let runLengths = [0, 0, 1, 2, 5, 13, 14, 15, 16, 17, 30, 31, 32, 33, 59, 60, 61, 70, 200]
    private static let fillers = ["a", "é", "€", "😀", "ab", "x€y", "e\u{301}"]
    private static let escapes = ["&", "<", ">", "\"", "'"]

    private static func randomPiece(_ generator: inout SplitMix64) -> String {
        var piece = ""
        for _ in 0..<Int.random(in: 0...12, using: &generator) {
            let filler = fillers.randomElement(using: &generator) ?? "a"
            let length = runLengths.randomElement(using: &generator) ?? 0
            piece += String(String(repeating: filler, count: length).unicodeScalars.prefix(length))
            if Bool.random(using: &generator) {
                piece += escapes.randomElement(using: &generator) ?? "&"
            }
        }
        return piece
    }

    @Test func randomPiecesAreEscapedScalarByScalar() {
        var generator = SplitMix64(seed: Self.seed)
        var scratch: [UInt8] = []
        for _ in 0..<3_000 {
            let piece = Self.randomPiece(&generator)
            let expected = Self.reference(piece)
            var buffer = OutputBuffer()
            #expect(buffer.appendEscapingHTML("<", scratch: &scratch))
            #expect(buffer.appendEscapingHTML(piece, scratch: &scratch))
            let written = buffer.text.utf8.dropFirst(4)
            guard written.elementsEqual(expected.utf8), buffer.byteCount == expected.utf8.count + 4, scratch.isEmpty
            else {
                Issue.record("\(piece.debugDescription) was not escaped as \(expected.debugDescription)")
                return
            }
        }
    }

    @Test(arguments: [3, 15, 16, 64, 100_000])
    func aPieceThatDoesNotFitUnescapedIsRefusedBeforeItsBytesAreCopied(length: Int) {
        var buffer = OutputBuffer.assignment(limit: length + 1)
        var scratch: [UInt8] = []
        #expect(buffer.appendEscapingHTML("ok", scratch: &scratch))
        #expect(!buffer.appendEscapingHTML(String(repeating: "a", count: length), scratch: &scratch))
        #expect(scratch.capacity == 0)
        #expect(buffer.text == "ok")
        #expect(buffer.byteCount == 2)
    }

    @Test(arguments: [3, 15, 16, 64, 100_000])
    func aPieceThatDoesNotFitEscapedIsRefusedWhole(length: Int) {
        var buffer = OutputBuffer.assignment(limit: length * 5 + 1)
        var scratch: [UInt8] = []
        #expect(buffer.appendEscapingHTML("ok", scratch: &scratch))
        #expect(!buffer.appendEscapingHTML(String(repeating: "&", count: length), scratch: &scratch))
        #expect(scratch.isEmpty)
        #expect(buffer.text == "ok")
        #expect(buffer.appendEscapingHTML(String(repeating: "&", count: length - 1) + "a", scratch: &scratch))
        #expect(buffer.byteCount == length * 5 - 2)
    }

    @Test func theScratchKeepsItsStorageBetweenPiecesButNotALargePiecesStorage() {
        var buffer = OutputBuffer()
        var scratch: [UInt8] = []
        #expect(buffer.appendEscapingHTML(String(repeating: "<b>", count: 100), scratch: &scratch))
        let kept = scratch.capacity
        #expect(scratch.isEmpty)
        #expect(kept >= 300)
        #expect(buffer.appendEscapingHTML(String(repeating: "<i>", count: 100), scratch: &scratch))
        #expect(scratch.capacity == kept)
        #expect(buffer.appendEscapingHTML(String(repeating: "&", count: 100_000), scratch: &scratch))
        #expect(scratch.capacity == 0)
        #expect(buffer.byteCount == 2 * 900 + 500_000)
    }
}
