import Liquid
import LiquidTestSupport
import Testing

/// `replace` and `replace_first` read their replacement as Ruby's `gsub` and `sub` do. The expected values are
/// Ruby's.
@Suite("Back-references in replace")
struct RubyReplacementTests {
    @Test func backReferencesStandForTheMatchAndItsSurroundings() throws {
        #expect(try apply("replace", "abc", ["b", #"[\0|\&|\`|\'|\\|\1|\9]"#]) == #"a[b|b|a|c|\||]c"#)
        #expect(try apply("replace", "abcb", ["b", #"\`"#]) == "aacabc")
        #expect(try apply("replace", "abc", ["b", #"\'"#]) == "acc")
        #expect(try apply("replace_first", "abcb", ["b", #"[\`\0\'\9]"#]) == "a[abcb]cb")
        #expect(try apply("replace", "aXbXc", ["X", #"\\0"#]) == #"a\0b\0c"#)
        #expect(failure("replace", "abc", ["b", #"\k<name>"#])?.message == "undefined group name reference: name")
        #expect(failure("replace_first", "abc", ["b", #"x\k<>"#])?.kind == .render)
        #expect(try apply("replace", "abc", ["z", #"\k<name>"#]) == "abc")
    }

    @Test func otherBackslashesAreKept() throws {
        #expect(try apply("replace", "abc", ["b", #"\"#]) == #"a\c"#)
        #expect(try apply("replace", "abc", ["b", #"\z\n"#]) == #"a\z\nc"#)
        #expect(try apply("replace", "abc", ["b", #"\k"#]) == #"a\kc"#)
        #expect(failure("replace", "abc", ["b", #"\k<x"#])?.message == "invalid group name reference format")
        #expect(try apply("replace_last", "abc", ["b", #"\0"#]) == #"a\0c"#)
    }

    @Test func anEmptyPatternMatchesBetweenCharacters() throws {
        #expect(try apply("replace", "héllo", ["", #"<\`>"#]) == "<>h<h>é<hé>l<hél>l<héll>o<héllo>")
        #expect(try apply("replace", "", ["", #"x\0"#]) == "x")
        #expect(try apply("replace", "ab", ["", "-"]) == "-a-b-")
    }

    @Test func aReplacementThatRepeatsTheTextStopsAtTheLimit() {
        let text = String(repeating: "b", count: 1 << 12)
        let error = failure("replace", .string(text), ["b", #"\`\'"#], context: FilterHarness.limited(1 << 16))
        #expect(error?.kind == .limitExceeded(.assignBytes))
        #expect(
            failure("replace", .string(text), ["", #"\`"#], context: FilterHarness.limited(1 << 16))?.kind
                == .limitExceeded(.assignBytes))
    }

    /// Escapes that write nothing are dropped when the replacement is read, so a replacement made of thousands of
    /// them costs nothing per match; escapes that write an empty match are charged per match.
    @Test func escapesThatWriteNothingCostNothingPerMatch() throws {
        let nothing = String(repeating: #"\1"#, count: 1 << 15)
        let text = String(repeating: "a", count: 1 << 15)
        let clock = ContinuousClock()
        let start = clock.now
        #expect(try apply("replace", .string(text), ["a", .string(nothing)]) == "")
        #expect(clock.now - start < .seconds(2))
        let empties = String(repeating: #"\0"#, count: 1 << 15)
        #expect(failure("replace", .string(text), ["", .string(empties)])?.kind == .limitExceeded(.assignBytes))
        #expect(try apply("replace", "abc", ["b", #"<\1\2>\\x\9"#]) == #"a<>\xc"#)
    }
}
