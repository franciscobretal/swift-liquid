import Liquid
import LiquidTestSupport
import Testing

@Suite("Array filters")
struct ArrayFilterTests {
    private let products: LiquidValue = [
        ["title": "Hat", "price": 10, "tags": ["summer"]],
        ["title": "Scarf", "price": 25, "tags": ["winter", "wool"]],
        ["title": "Gloves", "price": 15.5],
    ]

    @Test func size() throws {
        #expect(try apply("size", "日本", []) == 2)
        #expect(try apply("size", [1, 2, 3], []) == 3)
        #expect(try apply("size", ["a": 1], []) == 1)
        #expect(try apply("size", .range(LiquidRange(1, 10)), []) == 10)
        #expect(try apply("size", .range(LiquidRange(Int.min, Int.max)), []) == .int(Int.max))
        #expect(try apply("size", 5, []) == 8)
        #expect(try apply("size", 5.5, []) == 0)
        #expect(try apply("size", .null, []) == 0)
        #expect(try apply("size", .drop(AnyLiquidDrop(Shelf())), []) == 2)
        #expect(failure("size", [], ["x"])?.kind == .argument)
    }

    @Test func join() throws {
        #expect(try apply("join", ["a", "b"], ["#"]) == "a#b")
        #expect(try apply("join", ["a", "b"], []) == "a b")
        #expect(try apply("join", ["a", "b"], [.null]) == "ab")
        #expect(try apply("join", ["a", ["b", ["c"]], 1, .null], ["-"]) == "a-b-c-1-")
        #expect(try apply("join", [["k": 1]], [","]) == #"{"k"=>1}"#)
        #expect(try apply("join", .range(LiquidRange(1, 3)), ["#"]) == "1#2#3")
        #expect(try apply("join", "a,b", ["#"]) == "a,b")
        #expect(try apply("join", .null, ["#"]) == "")
        #expect(try apply("join", .drop(AnyLiquidDrop(Shelf())), ["+"]) == "hat+scarf")
        #expect(failure("join", [], ["#", 1])?.kind == .argument)
    }

    @Test func firstAndLast() throws {
        #expect(try apply("first", ["a", "b"], []) == "a")
        #expect(try apply("last", ["a", "b"], []) == "b")
        #expect(try apply("first", [], []) == .null)
        #expect(try apply("first", "hello", []) == "h")
        #expect(try apply("last", "hello", []) == "o")
        #expect(try apply("first", "", []) == "")
        #expect(try apply("first", ["b": 1, "c": 2], []) == ["b", 1])
        #expect(try apply("last", ["b": 1], []) == .null)
        #expect(try apply("first", .range(LiquidRange(5, 1)), []) == 5)
        #expect(try apply("last", .range(LiquidRange(1, 3)), []) == 3)
        #expect(try apply("first", 12, []) == .null)
        #expect(try apply("first", .drop(AnyLiquidDrop(Shelf())), []) == "hat")
        #expect(try apply("last", .drop(AnyLiquidDrop(Shelf())), []) == "scarf")
    }

    @Test func concat() throws {
        #expect(try apply("concat", ["a", ["b"]], [["c", ["d"]]]) == ["a", "b", "c", ["d"]])
        #expect(try apply("concat", .null, [["c"]]) == ["c"])
        #expect(try apply("concat", "ab", [["c"]]) == ["ab", "c"])
        #expect(try apply("concat", .range(LiquidRange(1, 2)), [[3]]) == [1, 2, 3])
        #expect(failure("concat", [], [5])?.message == "concat filter requires an array argument")
        #expect(failure("concat", [], [.null])?.kind == .argument)
        #expect(failure("concat", [], [])?.kind == .argument)
    }

    @Test func reverseCompactAndUniq() throws {
        #expect(try apply("reverse", ["a", ["b", "c"]], []) == ["c", "b", "a"])
        #expect(try apply("reverse", 123, []) == [123])
        #expect(try apply("compact", ["a", .null, ["b", .null]], []) == ["a", "b"])
        #expect(try apply("uniq", ["a", "b", "a", 1, 1.0, .safe("a")], []) == ["a", "b", 1, 1.0])
        #expect(try apply("uniq", ["a", [], ["k": 1], ["k": 1]], []) == ["a", ["k": 1]])
        #expect(try apply("uniq", .null, []) == [])
        #expect(failure("uniq", [], ["a", "b"])?.kind == .argument)
    }

    @Test func compactAndUniqByProperty() throws {
        let items: LiquidValue = [["t": "a", "n": 1], ["t": .null, "n": 2], ["t": "a", "n": 3], ["n": 4]]
        #expect(try apply("compact", items, ["t"]) == [["t": "a", "n": 1], ["t": "a", "n": 3]])
        #expect(try apply("uniq", items, ["t"]) == [["t": "a", "n": 1], ["t": .null, "n": 2]])
        #expect(try apply("compact", [["t": 1], 2.5], ["t"]) == .null)
        #expect(try apply("uniq", [["t": 1], .null], ["t"]) == .null)
        #expect(failure("compact", [1], ["t"])?.message == "cannot select the property 't'")
        #expect(failure("uniq", [1], ["t"])?.kind == .argument)
        #expect(try apply("compact", [], ["t"]) == [])
    }

    @Test func map() throws {
        #expect(try apply("map", products, ["title"]) == ["Hat", "Scarf", "Gloves"])
        #expect(try apply("map", products, ["missing"]) == [.null, .null, .null])
        #expect(try apply("map", ["title": "Hat"], ["title"]) == ["Hat"])
        #expect(try apply("map", [["title": "a"], [["title": "b"]]], ["title"]) == ["a", "b"])
        #expect(try apply("map", ["abc", 2.5, .null], ["b"]) == ["b", .null, .null])
        #expect(try apply("map", [1, 2], ["to_liquid"]) == [1, 2])
        #expect(try apply("map", [.drop(AnyLiquidDrop(Shelf()))], ["name"]) == ["shelf"])
        #expect(failure("map", [["title": "a"], 5], ["title"])?.message == "cannot select the property 'title'")
        #expect(failure("map", 123, ["title"])?.kind == .argument)
        #expect(failure("map", [], [])?.kind == .argument)
    }

    @Test func sum() throws {
        #expect(try apply("sum", [1, 2, 3], []) == 6)
        #expect(try apply("sum", ["-1", "-2"], []) == -3)
        #expect(try apply("sum", [1, [2, [3]]], []) == 6)
        #expect(try apply("sum", [0.1, 0.2], []) == 0.3)
        #expect(try apply("sum", [1, 0.5], []) == 1.5)
        #expect(try apply("sum", [], []) == 0)
        #expect(try apply("sum", products, ["price"]) == 50.5)
        #expect(try apply("sum", [["k": [1, 2]], ["k": 3], 2.5], ["k"]) == 6)
        #expect(try apply("sum", .range(LiquidRange(1, 100)), []) == 5050)
        #expect(failure("sum", [1, 2], ["k"])?.message == "cannot select the property 'k'")
        let long = String(repeating: "a", count: 199) + "é" + String(repeating: "b", count: 1000)
        #expect(
            failure("map", [1], [.string(long)])?.message
                == "cannot select the property '\(String(repeating: "a", count: 199))…'")
        let exact = String(repeating: "c", count: 200)
        #expect(failure("map", [1], [.string(exact)])?.message == "cannot select the property '\(exact)'")
        #expect(
            failure("map", [1], [.array(Array(repeating: "x", count: 100))])?.message
                == "cannot select the property '…'")
        #expect(failure("sum", [.int(Int.max), 1], [])?.message == "integer overflow")
    }

    @Test func arraysAreBoundedByTheLimit() {
        let context = FilterHarness.limited(5 * FilterHarness.elementCost)
        let separator = LiquidValue.string(String(repeating: "+", count: 5 * FilterHarness.elementCost))
        let five: LiquidValue = [1, 2, 3, 4, 5]
        let six: LiquidValue = [1, 2, 3, 4, 5, 6]
        #expect(failure("reverse", five, [], context: context) == nil)
        #expect(failure("reverse", six, [], context: context)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("concat", five, [[6]], context: context)?.kind == .limitExceeded(.assignBytes))
        #expect(
            failure("map", [[1, 2, 3], [4, 5, 6]], ["x"], context: context)?.kind == .limitExceeded(.assignBytes))
        #expect(failure("join", five, [","], context: context) == nil)
        #expect(
            failure("join", ["0123456789", "0123456789"], [separator], context: context)?.kind
                == .limitExceeded(.assignBytes))
        #expect(
            failure("uniq", .drop(AnyLiquidDrop(Shelf(count: 6))), [], context: context)?.kind
                == .limitExceeded(.assignBytes))
    }

    @Test func rangesAreNeverMaterialisedPastTheLimit() {
        let huge: LiquidValue = .range(LiquidRange(1, Int.max))
        #expect(failure("join", huge, [","])?.kind == .limitExceeded(.assignBytes))
        #expect(failure("sum", huge, [])?.kind == .limitExceeded(.assignBytes))
        #expect(failure("reverse", .range(LiquidRange(Int.min, Int.max)), [])?.kind == .limitExceeded(.assignBytes))
        #expect(
            failure("reverse", .range(LiquidRange(1, 6)), [], context: FilterHarness.limited(40))?.kind
                == .limitExceeded(.assignBytes))
        #expect((try? apply("reverse", .range(LiquidRange(3, 1)), [])) == [])
    }

    /// What Filters.md says of elements that cannot be read: the filter returns `nil`, except `map` and `sum`.
    @Test func unreadableElementsMakeTheFilterReturnNil() throws {
        let elements: LiquidValue = [.null, true, 1.5, ["title": "Hat", "price": 3]]
        #expect(try apply("map", elements, ["title"]) == [.null, .null, .null, "Hat"])
        #expect(try apply("sum", elements, ["price"]) == 3)
        let returningNil = ["where", "reject", "find", "has", "find_index", "sort", "sort_natural", "uniq", "compact"]
        for filter in returningNil {
            #expect(try apply(filter, elements, ["title"]) == .null, "\(filter)")
        }
        #expect(try apply("url_encode", .null, []) == .null)
        #expect(try apply("url_decode", .null, []) == .null)
    }

    /// A drop with no elements is a list of itself, as Shopify's `InputIterator` wraps it; filters that ask the
    /// input itself for `first`, `last` or `size` find nothing.
    @Test func aDropWithoutElementsIsAListOfItself() throws {
        let drop = LiquidValue.drop(AnyLiquidDrop(Label()))
        #expect(try apply("first", drop, []) == .null)
        #expect(try apply("last", drop, []) == .null)
        #expect(try apply("size", drop, []) == 0)
        #expect(try apply("join", drop, []) == "")
        #expect(try apply("map", drop, ["title"]) == ["Hat"])
        #expect(try apply("where", drop, ["title", "Hat"]) == [drop])
        #expect(try apply("reject", drop, ["title"]) == [])
        #expect(try apply("find", drop, ["title", "Hat"]) == drop)
        #expect(try apply("find_index", drop, ["title", "Hat"]) == 0)
        #expect(try apply("has", drop, ["title", "Hat"]) == true)
        #expect(try apply("sum", drop, []) == 0)
        #expect(try apply("concat", drop, [[1]]) == [drop, 1])
        for filter in ["sort", "sort_natural", "reverse", "compact", "uniq"] {
            #expect(try apply(filter, drop, []) == [drop])
        }
    }
}

/// A collection drop of products, read by name.
final class Shelf: LiquidDrop {
    let count: Int

    init(count: Int = 2) {
        self.count = count
    }

    func value(for key: String) -> LiquidValue? { key == "name" ? "shelf" : nil }
    var liquidSize: Int? { count }
    var liquidElements: [LiquidValue]? { count == 2 ? ["hat", "scarf"] : Array(repeating: "x", count: count) }
}

final class Label: LiquidDrop {
    func value(for key: String) -> LiquidValue? { key == "title" ? "Hat" : nil }
}
