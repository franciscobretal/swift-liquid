import Liquid
import LiquidTestSupport
import Testing

@Suite("Replace filters")
struct ReplaceFilterTests {
    private let sentence: LiquidValue = "Take my protein pills and put my helmet on"

    @Test func replace() throws {
        #expect(try apply("replace", sentence, ["my", "your"]) == "Take your protein pills and put your helmet on")
        #expect(try apply("replace", "hello", ["ll"]) == "heo")
        #expect(try apply("replace", "aaaa", ["aa", "b"]) == "bb")
        #expect(try apply("replace", "hello", [5, "x"]) == "hello")
        #expect(try apply("replace", 5, ["5", "five"]) == "five")
        #expect(try apply("replace", .null, ["a", "b"]) == "")
        #expect(try apply("replace", "日本語", ["本", "x"]) == "日x語")
    }

    @Test func replaceWithAnEmptyPatternInterleaves() throws {
        #expect(try apply("replace", "abc", [.null, "#"]) == "#a#b#c#")
        #expect(try apply("replace", "", ["", "#"]) == "#")
        #expect(try apply("replace", "é", ["", "-"]) == "-é-")
        #expect(try apply("remove", "abc", [""]) == "abc")
    }

    @Test func replaceFirstAndLast() throws {
        #expect(
            try apply("replace_first", sentence, ["my", "your"]) == "Take your protein pills and put my helmet on")
        #expect(
            try apply("replace_last", sentence, ["my", "your"]) == "Take my protein pills and put your helmet on")
        #expect(try apply("replace_first", "abc", ["", "#"]) == "#abc")
        #expect(try apply("replace_last", "abc", ["", "#"]) == "abc#")
        #expect(try apply("replace_first", "abc", ["x", "#"]) == "abc")
        #expect(try apply("replace_last", "abc", ["x", "#"]) == "abc")
        #expect(try apply("replace_last", "aaa", ["aa", "b"]) == "ab")
        #expect(try apply("replace_first", "hello", ["l"]) == "helo")
    }

    @Test func remove() throws {
        let text: LiquidValue = "I strained to see the train through the rain"
        #expect(try apply("remove", text, ["rain"]) == "I sted to see the t through the ")
        #expect(try apply("remove_first", text, ["rain"]) == "I sted to see the train through the rain")
        #expect(try apply("remove_last", text, ["rain"]) == "I strained to see the train through the ")
    }

    @Test func argumentCounts() {
        #expect(failure("replace", "a", [])?.message == "wrong number of arguments (given 1, expected 2..3)")
        #expect(failure("replace", "a", ["a", "b", "c"])?.kind == .argument)
        #expect(failure("replace_last", "a", ["a"])?.message == "wrong number of arguments (given 2, expected 3)")
        #expect(failure("remove", "a", [])?.kind == .argument)
        #expect(failure("remove_first", "a", ["a", "b"])?.kind == .argument)
        #expect(failure("remove_last", "a", [])?.kind == .argument)
    }

    @Test func replacementsAreBoundedByTheLimit() {
        let context = FilterHarness.limited(100)
        let text: LiquidValue = .string(String(repeating: "a", count: 50))
        #expect(failure("replace", text, ["a", "bb"], context: context) == nil)
        #expect(failure("replace", text, ["a", "bbb"], context: context)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("replace", text, ["", "x"], context: context)?.kind == .limitExceeded(.assignBytes))
        let long: LiquidValue = .string(String(repeating: "x", count: 101))
        #expect(failure("replace_first", "a", ["a", long], context: context)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("replace_last", "a", ["a", long], context: context)?.kind == .limitExceeded(.assignBytes))
    }

    @Test func hostilePatternsTakeLinearTime() {
        let haystack = String(repeating: "a", count: 80_000)
        let needle = String(repeating: "a", count: 40_000) + "b"
        let growth = Scaling.bestTimes(
            runs: 3,
            small: { _ = try? apply("replace", .string(String(haystack.prefix(10_000))), [.string(needle), "x"]) },
            large: { _ = try? apply("replace", .string(haystack), [.string(needle), "x"]) })
        #expect(growth.large / max(growth.small, .microseconds(200)) < 40)
    }
}
