import Liquid
import LiquidTestSupport
import Testing

@Suite("Property filters")
struct PropertyFilterTests {
    private let articles: LiquidValue = [
        ["title": "Spring", "published": true, "author": "ada"],
        ["title": "Summer", "published": false, "author": "grace"],
        ["title": "Autumn", "published": .null],
        ["title": "Winter", "published": true, "author": "ada"],
    ]

    @Test func whereKeepsTruthyOrEqualProperties() throws {
        #expect(try apply("map", apply("where", articles, ["published"]), ["title"]) == ["Spring", "Winter"])
        #expect(try apply("map", apply("where", articles, ["author", "ada"]), ["title"]) == ["Spring", "Winter"])
        #expect(try apply("map", apply("where", articles, ["published", false]), ["title"]) == ["Summer"])
        #expect(try apply("map", apply("where", articles, ["published", .null]), ["title"]) == ["Spring", "Winter"])
        #expect(try apply("where", articles, [.null]) == [])
        #expect(try apply("where", [["n": 1.0]], ["n", 1]) == [["n": 1.0]])
        #expect(try apply("where", [["n": "1"]], ["n", 1]) == [])
        #expect(try apply("where", .null, ["n"]) == [])
    }

    @Test func rejectKeepsTheRest() throws {
        #expect(try apply("map", apply("reject", articles, ["published"]), ["title"]) == ["Summer", "Autumn"])
        #expect(try apply("map", apply("reject", articles, ["author", "ada"]), ["title"]) == ["Summer", "Autumn"])
        #expect(try apply("reject", "foobar", ["oo"]) == [])
        #expect(try apply("reject", "foobar", ["xx"]) == ["foobar"])
    }

    @Test func elementsThatCannotBeIndexedGiveNil() throws {
        #expect(try apply("where", ["x", .null, "z"], ["z"]) == .null)
        #expect(try apply("reject", [true], ["z"]) == .null)
        #expect(try apply("has", ["x", .null, "z"], ["z"]) == .null)
        #expect(try apply("find", [["z": 1], 2.5], ["z", 1]) == ["z": 1])
        #expect(try apply("find_index", [2.5], ["z"]) == .null)
    }

    @Test func elementsIndexedByTheWrongTypeAreErrors() throws {
        #expect(failure("where", 123, ["title"])?.message == "cannot select the property 'title'")
        #expect(failure("reject", ["x", 1], ["c"])?.kind == .argument)
        #expect(failure("has", [1, 2], ["2"])?.kind == .argument)
        #expect(try apply("where", ["abc"], [.null]) == .null)
        #expect(try apply("reject", ["abc", 1, [2]], [.null]) == .null)
        #expect(try apply("where", [["k": 1], ["k": .null]], [.null]) == [])
        #expect(failure("where", [[1]], ["a"])?.kind == .argument)
        #expect(failure("where", [], [])?.kind == .argument)
        #expect(failure("where", [], ["a", "b", "c"])?.message == "wrong number of arguments (given 4, expected 2..3)")
    }

    @Test func rubyIndexingOfStringsIntegersAndArrays() throws {
        #expect(try apply("find", ["x", "zoo"], ["oo"]) == "zoo")
        #expect(try apply("find", ["abc"], [1]) == "abc")
        #expect(try apply("map", ["abc"], [-1]) == ["c"])
        #expect(try apply("map", ["abc"], [1.9]) == ["b"])
        #expect(try apply("map", ["abc"], [5]) == [.null])
        #expect(try apply("has", [1, 2, 3], [1]) == true)
        #expect(try apply("map", [5, -1], [2]) == [1, 1])
        #expect(try apply("map", [5, -1, 5], [-1]) == [0, 0, 0])
        #expect(try apply("map", [5, -1], [64]) == [0, 1])
        #expect(try apply("map", [["k": 1]], [1]) == [.null])
        #expect(failure("map", ["abc"], [.double(.nan)])?.kind == .argument)
        #expect(failure("map", ["abc"], [true])?.kind == .argument)
    }

    @Test func hasFindAndFindIndex() throws {
        #expect(try apply("has", articles, ["author", "grace"]) == true)
        #expect(try apply("has", articles, ["author", "linus"]) == false)
        #expect(try apply("has", [], ["author"]) == false)
        #expect(try apply("find", articles, ["author", "ada"]) == apply("first", articles, []))
        #expect(try apply("find", articles, ["author", "linus"]) == .null)
        #expect(try apply("find_index", articles, ["author", "grace"]) == 1)
        #expect(try apply("find_index", articles, ["author", "linus"]) == .null)
        #expect(try apply("find_index", ["z": 42], ["z"]) == 0)
        #expect(try apply("has", "zoo", ["z"]) == true)
    }

    @Test func dropsAreReadByKey() throws {
        let drop = LiquidValue.drop(AnyLiquidDrop(Shelf()))
        #expect(try apply("where", [drop], ["name", "shelf"]) == [drop])
        #expect(try apply("where", [drop], [1]) == [])
    }
}
