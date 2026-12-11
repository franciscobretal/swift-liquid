import LiquidTestSupport
import Testing

@testable import Liquid

/// The lexer finds a verbatim block by the bytes of a tag's name, without building a string.
@Suite("Verbatim block table")
struct VerbatimBlockTableTests {
    private func table(_ names: [String]) -> VerbatimBlockTable {
        var table = VerbatimBlockTable()
        for name in names {
            table.add(VerbatimBlockEntry(name: name, block: HighlightBlock.self))
        }
        return table
    }

    private func index(of word: String, in table: VerbatimBlockTable) -> Int32? {
        let source = Array("{% \(word) %}".utf8)
        return table.index(named: 3..<(3 + word.utf8.count), in: source)
    }

    @Test func findsEachNameAtItsPosition() {
        let table = table(["code", "highlight", "cue"])
        #expect(index(of: "code", in: table) == 0)
        #expect(index(of: "highlight", in: table) == 1)
        #expect(index(of: "cue", in: table) == 2)
        #expect(table.entries[1].endNameBytes == Array("endhighlight".utf8))
    }

    @Test(arguments: ["cod", "codes", "Code", "c", "endcode", "if", "x", "_"])
    func otherNamesAreNotFound(word: String) {
        #expect(index(of: word, in: table(["code", "cue"])) == nil)
    }

    /// The first-byte mask folds bytes 64 apart together; the bytes still decide.
    @Test func bytesThatShareAMaskBitAreTold() {
        let table = table(["a"])
        #expect(index(of: "!", in: table) == nil)
        #expect(index(of: "A", in: table) == nil)
        #expect(index(of: "a", in: table) == 0)
    }

    @Test func emptyTableFindsNothing() {
        let table = VerbatimBlockTable()
        #expect(table.isEmpty)
        #expect(index(of: "code", in: table) == nil)
        #expect(table.index(named: 0..<0, in: []) == nil)
    }
}
