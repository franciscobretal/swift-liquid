import Liquid
import LiquidTestSupport
import Testing

@Suite("Rendering conditions")
struct ConditionRenderingTests {
    private let globals: [String: LiquidValue] = [
        "one": 1, "onePointZero": 1.0, "text": "hello", "safe": .safe("hello"), "list": ["a", 1, 2.0],
        "object": ["k": 1], "emptyText": "", "spaces": " \n\t", "emptyList": [], "emptyObject": [:], "nothing": .null,
        "no": false, "yes": true, "range": .range(LiquidRange(1, 5)), "nan": .double(.nan),
    ]

    private func holds(_ condition: String) throws -> Bool {
        try Rendering.render("{% if \(condition) %}T{% else %}F{% endif %}", globals) == "T"
    }

    @Test(arguments: [
        ("one == 1", true), ("one == onePointZero", true), ("one == '1'", false), ("text == safe", true),
        ("list == list", true), ("object == object", true), ("nothing == nil", true), ("one != 2", true),
        ("one <> 1", false), ("no == false", true), ("range == range", true), ("list == emptyList", false),
        ("missing == nil", true), ("object == emptyObject", false),
    ])
    func equality(condition: String, expected: Bool) throws {
        #expect(try holds(condition) == expected, "\(condition)")
    }

    @Test(arguments: [
        ("emptyText == empty", true), ("emptyList == empty", true), ("emptyObject == empty", true),
        ("nothing == empty", false), ("text == empty", false), ("empty == emptyText", true),
        ("spaces == blank", true), ("nothing == blank", true), ("no == blank", true), ("emptyList == blank", true),
        ("yes == blank", false), ("one == blank", false), ("empty == empty", false), ("blank != empty", true),
        ("text != empty", true), ("empty", true), ("blank", true), ("one < empty", false),
        ("list contains empty", false), ("empty contains 'a'", false),
    ])
    func emptyAndBlank(condition: String, expected: Bool) throws {
        #expect(try holds(condition) == expected, "\(condition)")
    }

    @Test(arguments: [
        ("one < 2", true), ("one > 0.5", true), ("one <= 1.0", true), ("one >= 2", false), ("'a' < 'b'", true),
        ("'b' <= 'a'", false), ("'B' < 'a'", true), ("text >= 'hello'", true), ("nothing < 1", false),
        ("list < 1", false), ("yes > no", false), ("nan < 1", false), ("nan > 1", false), ("object > 1", false),
    ])
    func ordering(condition: String, expected: Bool) throws {
        #expect(try holds(condition) == expected, "\(condition)")
    }

    @Test func orderingANumberAndAStringFails() {
        let error = Rendering.error("x\n{% if 1 < 'a' %}{% endif %}")
        #expect(error?.kind == .argument)
        #expect(error?.message == "comparison of Integer with String failed")
        #expect(error?.location?.line == 2)
        #expect(Rendering.error("{% if 'a' > 1.5 %}{% endif %}")?.message == "comparison of String with 1.5 failed")
    }

    @Test(arguments: [
        ("text contains 'ell'", true), ("text contains 'xyz'", false), ("text contains ''", true),
        ("'a1' contains 1", true), ("list contains 'a'", true), ("list contains 2", true), ("list contains 3", false),
        ("object contains 'k'", true), ("object contains 'z'", false), ("object contains 1", false),
        ("range contains 3", true), ("range contains 3.5", true), ("range contains 6", false),
        ("range contains 'a'", false), ("text contains nothing", false), ("list contains no", false),
        ("nothing contains 'a'", false), ("one contains 1", false), ("safe contains 'll'", true),
        ("'aaab' contains 'aab'", true), ("'abab' contains 'abac'", false),
    ])
    func contains(condition: String, expected: Bool) throws {
        #expect(try holds(condition) == expected, "\(condition)")
    }

    @Test(arguments: [
        ("yes and no", false), ("yes or no", true), ("no or no", false), ("yes and yes", true),
        ("no and yes or yes", false), ("yes or no and no", true), ("no or yes and yes", true),
        ("nothing", false), ("one", true), ("emptyText", true), ("no or nothing or one", true),
    ])
    func logicalOperatorsGroupToTheRight(condition: String, expected: Bool) throws {
        #expect(try holds(condition) == expected, "\(condition)")
    }

    @Test func comparisonsStopAtTheFirstDecidingOperand() throws {
        #expect(try holds("no and 1 < 'a'") == false)
        #expect(try holds("yes or 1 < 'a'") == true)
    }
}
