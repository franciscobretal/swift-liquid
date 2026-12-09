import Liquid
import LiquidTestSupport
import Testing

@Suite("split")
struct SplitFilterTests {
    @Test func splitsOnText() throws {
        #expect(try apply("split", "Hi, how are you?", [" "]) == ["Hi,", "how", "are", "you?"])
        #expect(try apply("split", "a,b,,c", [","]) == ["a", "b", "", "c"])
        #expect(try apply("split", ",a,", [","]) == ["", "a"])
        #expect(try apply("split", ",,,", [","]) == [])
        #expect(try apply("split", "abc", [","]) == ["abc"])
        #expect(try apply("split", "", [","]) == [])
        #expect(try apply("split", "hello th1ere", [1]) == ["hello th", "ere"])
        #expect(try apply("split", "a::b", ["::"]) == ["a", "b"])
        #expect(try apply("split", 56, [" "]) == ["56"])
    }

    @Test func aSpaceSplitsOnRunsOfWhitespace() throws {
        #expect(try apply("split", "  a b\n\tc  ", [" "]) == ["a", "b", "c"])
        #expect(try apply("split", "   ", [" "]) == [])
    }

    @Test func anEmptySeparatorSplitsCharacters() throws {
        #expect(try apply("split", "abc", [""]) == ["a", "b", "c"])
        #expect(try apply("split", "日本", [.null]) == ["日", "本"])
        #expect(try apply("split", "", [""]) == [])
    }

    @Test func argumentCount() {
        #expect(failure("split", "a", [])?.kind == .argument)
        #expect(failure("split", "a", [" ", ","])?.kind == .argument)
    }

    @Test func splittingIsBoundedByTheLimit() {
        let context = FilterHarness.limited(3 * FilterHarness.elementCost + 3)
        let text: LiquidValue = .string(Array(repeating: "a", count: 10).joined(separator: ","))
        #expect(failure("split", text, [","], context: context)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("split", text, [""], context: context)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("split", "a,b,c", [","], context: context) == nil)
    }
}
