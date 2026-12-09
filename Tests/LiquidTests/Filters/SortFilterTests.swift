import Liquid
import LiquidTestSupport
import Testing

@Suite("Sort filters")
struct SortFilterTests {
    @Test func sortsValues() throws {
        #expect(try apply("sort", [1, 1000, 3.5, 30], []) == [1, 3.5, 30, 1000])
        #expect(try apply("sort", ["b", "a", "C", "B", "A"], []) == ["A", "B", "C", "a", "b"])
        #expect(try apply("sort", ["é", "e", "f"], []) == ["e", "f", "é"])
        #expect(try apply("sort", ["b", .null, "a"], []) == ["a", "b", .null])
        #expect(try apply("sort", [.null, .null], []) == [.null, .null])
        #expect(try apply("sort", [], []) == [])
        #expect(try apply("sort", 123, []) == [123])
        #expect(try apply("sort", .range(LiquidRange(1, 3)), []) == [1, 2, 3])
        #expect(try apply("sort", [true, true], []) == [true, true])
        #expect(
            try apply("sort", [.int(Int.max), 9.3e18, -1.5, .int(Int.min)], []) == [
                .int(Int.min), -1.5, .int(Int.max), 9.3e18,
            ])
    }

    @Test func sortsByProperty() throws {
        let items: LiquidValue = [["n": 10], ["n": 9], ["m": 1], ["n": 100]]
        #expect(try apply("sort", items, ["n"]) == [["n": 9], ["n": 10], ["n": 100], ["m": 1]])
        #expect(
            try apply("sort", [["n": [2, 1]], ["n": [1, 2]], ["n": [1]]], ["n"]) == [
                ["n": [1]], ["n": [1, 2]], ["n": [2, 1]],
            ])
        #expect(try apply("sort", [["n": 1], 2.5], ["n"]) == .null)
        #expect(try apply("sort", [["n": 1], .null, 5], ["n"]) == .null)
        #expect(failure("sort", [["n": 1], 5], ["n"])?.message == "cannot select the property 'n'")
    }

    @Test func incompatibleValuesAreAnError() {
        #expect(failure("sort", [1, "2"], [])?.message == "cannot sort values of incompatible types")
        #expect(failure("sort", [["a": 1], ["a": 2]], [])?.kind == .argument)
        #expect(failure("sort", [true, false], [])?.kind == .argument)
        #expect(failure("sort", [1, .double(.nan)], [])?.kind == .argument)
        #expect(failure("sort", [["n": [1]], ["n": ["a"]]], ["n"])?.kind == .argument)
        #expect(failure("sort", [], ["a", "b"])?.kind == .argument)
    }

    @Test func sortNaturalIgnoresCase() throws {
        #expect(try apply("sort_natural", ["b", "a", "C", "B", "A"], []) == ["a", "A", "b", "B", "C"])
        #expect(try apply("sort_natural", [9, 1111, 87], []) == [1111, 87, 9])
        #expect(try apply("sort_natural", [["k": 1], 1, "4"], []) == [1, "4", ["k": 1]])
        #expect(try apply("sort_natural", ["b", .null, "a"], []) == ["a", "b", .null])
        let items: LiquidValue = [["t": "foo"], ["t": "bar"], ["h": "Baz"], ["t": "Baz"]]
        #expect(try apply("sort_natural", items, ["t"]) == [["t": "bar"], ["t": "Baz"], ["t": "foo"], ["h": "Baz"]])
        #expect(try apply("sort_natural", [["t": 1], .null], ["t"]) == .null)
    }

    @Test func sortingIsBoundedByTheLimit() {
        let context = FilterHarness.limited(2 * FilterHarness.elementCost + 2)
        #expect(failure("sort", [3, 2, 1], [], context: context)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("sort_natural", [2, 1], [], context: context) == nil)
    }

    @Test func deeplyNestedArraysCannotBeSorted() {
        var deep: LiquidValue = 1
        for _ in 0..<200 {
            deep = [deep]
        }
        #expect(failure("sort", [["n": deep], ["n": deep]], ["n"])?.message == "The value nests more than 64 levels")
    }
}
