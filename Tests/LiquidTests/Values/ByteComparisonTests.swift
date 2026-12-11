import Testing

@testable import Liquid

/// Names and keys are equal when their UTF-8 bytes are. The comparison takes `String`'s own between ASCII strings,
/// which is byte for byte there, and reads the bytes of any other pair.
@Suite("Byte comparison")
struct ByteComparisonTests {
    private static let precomposed = "\u{E9}"
    private static let decomposed = "e\u{301}"
    /// Canonically equivalent to the ASCII letter K.
    private static let kelvin = "\u{212A}"
    /// Two marks of different combining classes in each order: equivalent, with the same number of bytes.
    private static let marks = "a\u{301}\u{316}"
    private static let marksSwapped = "a\u{316}\u{301}"

    @Test(arguments: ["", "a", "title", "a name of more than sixteen bytes", String(repeating: "x", count: 5_000)])
    func asciiTextIsASCIIAndEqualToItself(text: String) {
        #expect(text.isASCII)
        #expect(text.hasSameBytes(as: String(text.utf8.map { Character(UnicodeScalar($0)) })))
        #expect(!text.hasSameBytes(as: text + "b"))
        #expect(Name(text) == Name(String(Array(text))))
        #expect(Name(text) != Name(text + "b"))
    }

    @Test(arguments: [
        "\u{E9}", "e\u{301}", "\u{212A}", "na\u{EF}ve", "日本語", "😀", "a long name that ends outside ASCII: \u{E9}",
        String(repeating: "x", count: 5_000) + "\u{E9}",
    ])
    func otherTextIsNotASCIIAndEqualToItself(text: String) {
        #expect(!text.isASCII)
        #expect(text.hasSameBytes(as: String(decoding: Array(text.utf8), as: UTF8.self)))
        #expect(!text.hasSameBytes(as: text + "b"))
        #expect(Name(text) == Name(String(decoding: Array(text.utf8), as: UTF8.self)))
        #expect(!Name(text).isASCII)
    }

    @Test func textThatLostItsOnlyOtherCharacterIsASCIIAgain() {
        var text = "caf\u{E9}"
        text.removeLast()
        #expect(text.isASCII)
        #expect(text.hasSameBytes(as: "caf"))
        #expect(Name(text) == Name("caf"))
    }

    @Test(arguments: [
        ("\u{E9}", "e\u{301}"), ("\u{212A}", "K"), ("a\u{301}\u{316}", "a\u{316}\u{301}"),
        ("a long name that ends outside ASCII: \u{E9}", "a long name that ends outside ASCII: e\u{301}"),
    ])
    func equivalentTextWithOtherBytesDiffers(pair: (String, String)) {
        #expect(pair.0 == pair.1)
        #expect(!pair.0.hasSameBytes(as: pair.1))
        #expect(!pair.1.hasSameBytes(as: pair.0))
        #expect(Name(pair.0) != Name(pair.1))
        #expect(Name(pair.1) != Name(pair.0))
        #expect(Set([Name(pair.0), Name(pair.1)]).count == 2)
    }

    @Test func aNameKeepsItsTextCostAndDescription() {
        #expect(Name("title").cost == 0)
        #expect(Name(String(repeating: "x", count: 64)).cost == 2)
        #expect("\(Name("title"))" == "title")
        let literal: Name = "title"
        #expect(literal == Name("title"))
        #expect(Set([Name("a"), Name("a"), Name("b")]).count == 2)
    }

    @Test func anObjectFindsAParsedNameAsItFindsAKey() {
        for count in [0, 1, 8, 9, 30] {
            var object = LiquidObject((0..<count).map { ("key\($0)", .int($0)) })
            for name in ["key0", "key\(count - 1)", "key", "missing", Self.kelvin, Self.precomposed, ""] {
                #expect(object.value(for: Name(name)) == object[name], "\(name) among \(count) ASCII keys")
            }
            object[Self.precomposed] = "p"
            object["K"] = "letter"
            for name in ["key0", "K", Self.kelvin, Self.precomposed, Self.decomposed, "missing"] {
                #expect(object.value(for: Name(name)) == object[name], "\(name) among \(count) keys and others")
            }
            #expect(object.value(for: Name(Self.kelvin)) == nil)
            #expect(object.value(for: Name(Self.decomposed)) == nil)
            #expect(object.value(for: Name(Self.precomposed)) == "p")
        }
    }

    @Test func anObjectOfASCIIKeysNeverAnswersAnEquivalentName() {
        let object: LiquidObject = ["K": 1, "e": 2]
        #expect(object.value(for: Name(Self.kelvin)) == nil)
        #expect(object.value(for: Name("K")) == 1)
        #expect(object[Self.kelvin] == nil)
        // Removing the only key outside ASCII leaves the object answering as before.
        var mixed: LiquidObject = ["K": 1, Self.kelvin: 2]
        mixed[Self.kelvin] = nil
        #expect(mixed.value(for: Name("K")) == 1)
        #expect(mixed.value(for: Name(Self.kelvin)) == nil)
    }
}
